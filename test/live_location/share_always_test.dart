// Owner 2026-12-24 ("Ask user only once then it's allways on !"): the rider is
// asked once; after yes sharing is on by itself on every ride while the driver
// comes, also with the phone locked or another app in front. Never for a
// guest, after pickup, for a blocked account or on two rides at once.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/active_ride/application/ride_fix_watch.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _on = LiveLocationSettings(share: true, adjustPickupMeters: 0);

/// The phone's stream, as far as the ride page sees it.
class _Watch implements RideFixWatch {
  _Watch(this.phone);
  final _Phone phone;
  int starts = 0;
  bool startedAway = false;
  @override
  bool running = false;
  @override
  void start() {
    if (phone.away) startedAway = true;
    running = true;
    starts++;
  }

  @override
  void stop() => running = false;
  @override
  void back() {}
  @override
  Future<RideFix?> latest() async =>
      running && phone.finding == null && phone.fixOk && phone.allowed
      ? (point: GeoPoint(phone.lat, 18.06), accuracyMeters: 5.0)
      : null;
}

class _Phone {
  final bodies = <Map<String, Object?>>[];
  final watches = <_Watch>[];
  bool fixOk = true;
  bool allowed = true;
  bool away = false;
  bool coming = true;
  bool allowsWhenAsked = true;
  int asked = 0;
  int phoneAsked = 0;
  bool? says = true;
  bool closes = false;
  Completer<void>? thinking;
  Completer<void>? finding;
  double lat = 59.3310;
  int status = 200;
  String reason = '';
  int oneShots = 0;
  int looks = 0;

  late ApiClient api = ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient((r) async {
      bodies.add({
        ...jsonDecode(r.body) as Map<String, Object?>,
        'path': r.url.path,
      });
      if (status == 0) throw http.ClientException('no network');
      if (status == 200) return http.Response('{}', 200);
      return http.Response(
        jsonEncode({'code': 'conflict', 'reason': reason}),
        status,
        headers: {'content-type': 'application/json'},
      );
    }),
  );

  List<Map<String, Object?>> get points => [
    for (final b in bodies)
      if (b['sharing'] == true) b,
  ];
  bool get watching => watches.any((w) => w.running);

  Widget tools({
    String? trip = 'trp_1',
    LiveLocationSettings settings = _on,
    AdjustPickupPhase phase = AdjustPickupPhase.driverComing,
    Key? key,
  }) => RideLocationTools(
    key: key,
    tripId: trip,
    phase: phase,
    pickup: const GeoPoint(59.33, 18.06),
    driverName: 'Ali',
    settings: settings,
    senders: liveLocationSenders(api),
    onAdjust: (_) async => false,
    allowed: () async {
      looks++;
      return allowed;
    },
    fix: () async {
      oneShots++;
      await finding?.future;
      // The phone gives no one-time place in the background.
      if (!fixOk || !allowed || away) return null;
      return (point: GeoPoint(lat, 18.06), accuracyMeters: 5.0);
    },
    watch: () {
      final watch = _Watch(this);
      watches.add(watch);
      return watch;
    },
    request: () async {
      phoneAsked++;
      // T20: the phone's own question, open until [thinking] completes.
      await thinking?.future;
      if (allowsWhenAsked) allowed = true;
      return allowed;
    },
    stillComing: () => coming,
  );

  Widget app({
    String? trip = 'trp_1',
    LiveLocationSettings settings = _on,
    AdjustPickupPhase phase = AdjustPickupPhase.driverComing,
    Key? key,
    List<Widget> more = const [],
  }) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ListView(
        children: [
          tools(trip: trip, settings: settings, phase: phase, key: key),
          ...more,
        ],
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final toggle = find.byKey(const Key('share-location-switch'));
  late _Phone phone;

  void read(String id, {String? guest}) =>
      GuestNames.instance.readTrip({'tripId': id, 'guestName': ?guest});

  setUp(() {
    GuestNames.instance.clearForTest();
    for (final id in const ['trp_1', 'trp_2']) {
      read(id);
    }
    SharedPreferences.setMockInitialValues({});
    phone = _Phone();
  });

  void answered(String answer, [Map<String, Object> more = const {}]) =>
      SharedPreferences.setMockInitialValues({
        ShareLocationMemory.answerKey: answer,
        ...more,
      });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump();
    }
  }

  void go(WidgetTester t, List<AppLifecycleState> states) {
    for (final state in states) {
      phone.away =
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused;
      t.binding.handleAppLifecycleStateChanged(state);
    }
  }

  const leave = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const back = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  bool on(WidgetTester t) => t.widget<Switch>(toggle).value;
  Future<void> wait(WidgetTester t, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await settle(t);
  }

  Future<void> show(WidgetTester t, [Widget? app]) async {
    await t.pumpWidget(app ?? phone.app());
    await settle(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    go(t, const [AppLifecycleState.resumed]);
    await settle(t);
    expect(phone.watching, isFalse, reason: 'nothing runs with no ride');
    final sent = phone.bodies.length;
    await t.pump(const Duration(minutes: 1));
    expect(phone.bodies, hasLength(sent));
  }

  // T20 (4) (owner 27 Dec, option B "Rider + all places on"): the switch is
  // ON from the start of every ride where the zone shares, with no question
  // first; the rider can switch it off for that ride.
  group('T20: on by default', () {
    testWidgets('on from the start, no question', (t) async {
      await show(t);
      expect(phone.asked, 0);
      expect(on(t), isTrue);
      expect(phone.points, hasLength(1));
      await end(t);
    });

    testWidgets('an old "Not now" does not keep it off', (t) async {
      answered('not_now');
      await show(t);
      expect(phone.asked, 0);
      expect(on(t), isTrue);
      await end(t);
    });

    testWidgets('off by hand: off for that ride, on again on the next', (
      t,
    ) async {
      await show(t);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isFalse);
      await show(t, phone.app(key: UniqueKey()));
      expect(on(t), isFalse, reason: 'off for that ride');
      await show(t, phone.app(trip: 'trp_2', key: UniqueKey()));
      expect(on(t), isTrue);
      expect(phone.asked, 0);
      await end(t);
    });

    testWidgets('location not allowed yet: the phone\'s own question comes, '
        'then on', (t) async {
      phone.allowed = false;
      await show(t);
      expect(phone.asked, 0);
      expect(phone.phoneAsked, 1);
      expect(on(t), isTrue);
      await end(t);
    });

    testWidgets('never for a guest or with the zone\'s switch off', (t) async {
      read('trp_1', guest: 'Sara');
      await show(t);
      expect(phone.points, isEmpty);
      await show(
        t,
        phone.app(
          trip: 'trp_2',
          key: UniqueKey(),
          settings: const LiveLocationSettings(share: false),
        ),
      );
      expect(phone.points, isEmpty);
      expect(phone.asked, 0);
      await end(t);
    });
  });

  group('asked once', () {
    // T20 (4): these cases were about the once-only question; there is no
    // question now, so each checks the new rule for the same case.
    testWidgets('an old yes: on at once, and on by itself on the next ride, '
        'no question', (t) async {
      answered('yes');
      await show(t);
      expect(phone.asked, 0);
      expect(on(t), isTrue);
      expect(phone.points, hasLength(1));
      await show(t, phone.app(trip: 'trp_2', key: UniqueKey()));
      expect(phone.asked, 0);
      expect(on(t), isTrue);
      expect(phone.points.last['path'], contains('trp_2'));
      await end(t);
    });

    testWidgets('an old "Not now": sharing is on all the same; it only stops '
        'the phone\'s question by itself; off by hand is for that ride', (
      t,
    ) async {
      answered('not_now');
      phone.allowed = false;
      await show(t);
      expect(phone.asked, 0);
      expect(phone.phoneAsked, 0, reason: 'not by itself after a Not now');
      expect(find.text('Location access is off'), findsOneWidget);
      go(t, leave);
      go(t, back);
      await wait(t, 10);
      expect(phone.phoneAsked, 0);
      await t.tap(toggle);
      await settle(t);
      expect(phone.phoneAsked, 1, reason: 'a tap asks');
      expect(on(t), isTrue);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isFalse);
      await show(t, phone.app(key: UniqueKey()));
      expect(on(t), isFalse, reason: 'off for that ride');
      await show(t, phone.app(trip: 'trp_2', key: UniqueKey()));
      expect(on(t), isTrue, reason: 'the next ride is on');
      expect(phone.asked, 0);
      await end(t);
    });

    testWidgets('switched off and on again at the start: it stays on, '
        'nothing comes later to switch it off', (t) async {
      await show(t);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isFalse);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isTrue);
      await wait(t, 10);
      expect(on(t), isTrue);
      expect(phone.asked, 0);
      expect(phone.points.length, greaterThan(1));
      await end(t);
    });

    testWidgets('the phone\'s question, location still not allowed: asked '
        'once, not again by itself on this phone; a tap asks', (t) async {
      phone
        ..allowed = false
        ..allowsWhenAsked = false;
      await show(t);
      expect(phone.phoneAsked, 1);
      expect(on(t), isFalse);
      await wait(t, 10);
      expect(phone.phoneAsked, 1);
      await show(t, phone.app(trip: 'trp_2', key: UniqueKey()));
      await wait(t, 10);
      expect(phone.phoneAsked, 1, reason: 'once per phone');
      await t.tap(toggle);
      await settle(t);
      expect(phone.phoneAsked, 2);
      expect(phone.asked, 0);
      await end(t);
    });

    testWidgets('the ride ends while the phone\'s question is open: nothing '
        'starts', (t) async {
      phone
        ..allowed = false
        ..thinking = Completer();
      await show(t);
      expect(phone.phoneAsked, 1);
      phone.coming = false;
      await show(t, phone.app(phase: AdjustPickupPhase.searching));
      phone.thinking!.complete();
      await settle(t);
      expect(phone.points, isEmpty);
      expect(phone.watching, isFalse);
      await end(t);
    });

    testWidgets('the same screen showing another ride: off for the first, on '
        'for the second', (t) async {
      answered('yes');
      await show(t);
      await show(t, phone.app(trip: 'trp_2'));
      await wait(t, 9);
      expect(on(t), isTrue);
      final offs = phone.bodies.where((b) => b['sharing'] == false);
      expect(offs.single['path'], contains('trp_1'));
      expect(phone.points.last['path'], contains('trp_2'));
      await end(t);
    });

    testWidgets('no question with the zone\'s switch off, for a guest, before '
        'the trip is read, or when the ride is not coming', (t) async {
      await show(
        t,
        phone.app(settings: const LiveLocationSettings(share: false)),
      );
      read('trp_g', guest: 'Sara');
      await show(t, phone.app(trip: 'trp_g', key: UniqueKey()));
      await show(t, phone.app(trip: 'trp_unread', key: UniqueKey()));
      phone.coming = false; // a blocked account says the same
      await show(t, phone.app(key: UniqueKey()));
      expect(phone.asked, 0);
      expect(phone.points, isEmpty);
      expect(phone.watches.every((w) => w.starts == 0), isTrue);
      await end(t);
    });

    testWidgets('after yes the phone\'s own question comes; refused: off with '
        'the line, no further question', (t) async {
      phone
        ..allowed = false
        ..allowsWhenAsked = false;
      await show(t);
      expect(phone.phoneAsked, 1);
      expect(on(t), isFalse);
      expect(find.text('Location access is off'), findsOneWidget);
      final looks = phone.looks;
      await show(t); // drawn again: no loop
      await show(t);
      await wait(t, 20);
      expect(phone.looks, looks);
      expect(phone.phoneAsked, 1);
      // Allowed in the phone's settings meanwhile.
      go(t, leave);
      phone.allowed = true;
      go(t, back);
      await settle(t);
      expect(on(t), isTrue);
      expect(find.text('Location access is off'), findsNothing);
      await end(t);
    });

    testWidgets('a new ride without the permission: the line, and the phone '
        'is not asked by itself; a tap asks', (t) async {
      answered('yes');
      phone.allowed = false;
      await show(t);
      expect(phone.phoneAsked, 0);
      expect(find.text('Location access is off'), findsOneWidget);
      await t.tap(toggle);
      await settle(t);
      expect(phone.phoneAsked, 1);
      expect(on(t), isTrue);
      await end(t);
    });
  });

  group('goes on with the app away', () {
    setUp(() => answered('yes'));

    testWidgets('locked for 5 minutes: a point every 8 s, never more', (
      t,
    ) async {
      await show(t);
      go(t, leave);
      phone.lat = 59.34;
      final before = phone.points.length;
      await wait(t, 300);
      expect(phone.points.length - before, inInclusiveRange(36, 38));
      expect(phone.points.last['lat'], 59.34);
      expect([
        for (final b in phone.bodies) b['sharing'],
      ], isNot(contains(false)));
      go(t, back);
      await settle(t);
      expect(on(t), isTrue);
      expect(phone.watches.single.starts, 1);
      await end(t);
    });

    testWidgets('picked up, cancelled or blocked while away: stops with '
        'nothing drawn', (t) async {
      await show(t);
      go(t, leave);
      await wait(t, 10);
      phone.coming = false;
      final points = phone.points.length;
      await wait(t, 60);
      expect(phone.points, hasLength(points));
      expect(phone.watching, isFalse);
      expect(phone.bodies.last['sharing'], false);
      await end(t);
    });

    testWidgets('the server keeps saying the ride is over: tried three times, '
        'then nothing runs any more', (t) async {
      await show(t);
      go(t, leave);
      final before = phone.points.length;
      phone
        ..status = 409
        ..reason = 'live_location_not_active';
      await wait(t, 40);
      expect(phone.watching, isFalse);
      expect(phone.points, hasLength(before + 3));
      final sent = phone.bodies.length;
      await wait(t, 60);
      expect(phone.bodies, hasLength(sent));
      phone.coming = false;
      go(t, back);
      await show(t);
      await wait(t, 60);
      expect(phone.bodies, hasLength(sent));
      await end(t);
    });

    testWidgets('429 and no network: goes on at the same pace', (t) async {
      await show(t);
      go(t, leave);
      phone.status = 429;
      await wait(t, 24);
      phone.status = 0;
      await wait(t, 24);
      phone.status = 200;
      final sent = phone.points.length;
      expect(sent, inInclusiveRange(6, 8));
      await wait(t, 16);
      expect(phone.points.length, sent + 2);
      expect(phone.watching, isTrue);
      await end(t);
    });

    testWidgets('no fix: nothing goes out, the switch stays on; the first new '
        'fix goes out', (t) async {
      await show(t);
      go(t, leave);
      phone.fixOk = false;
      await wait(t, 20);
      final sent = phone.points.length;
      await wait(t, 60);
      expect(phone.points, hasLength(sent), reason: 'never an old place');
      phone.fixOk = true;
      await wait(t, 9);
      expect(phone.points.length, greaterThan(sent));
      await end(t);
    });

    testWidgets('the permission is taken away: off, with the line', (t) async {
      await show(t);
      go(t, leave);
      phone.allowed = false;
      await wait(t, 20);
      expect(phone.watching, isFalse);
      final sent = phone.points.length;
      await wait(t, 30);
      expect(phone.points, hasLength(sent));
      go(t, back);
      await settle(t);
      expect(on(t), isFalse);
      expect(find.text('Location access is off'), findsOneWidget);
      await end(t);
    });

    testWidgets('locked before the first fix is there: still shares', (
      t,
    ) async {
      phone.fixOk = false;
      await t.pumpWidget(phone.app());
      await settle(t);
      go(t, leave);
      phone.fixOk = true;
      await wait(t, 9);
      expect(phone.points, isNotEmpty);
      expect(phone.watches.single.startedAway, isFalse);
      await end(t);
    });

    testWidgets(
      'the ride shows up while the app is away: nothing starts there, '
      'only back in front',
      (t) async {
        await show(t, phone.app(trip: null));
        go(t, leave);
        await show(t);
        await wait(t, 20);
        expect(phone.points, isEmpty);
        expect(phone.watching, isFalse);
        go(t, back);
        await settle(t);
        expect(on(t), isTrue);
        expect(phone.watches.single.startedAway, isFalse);
        await end(t);
      },
    );

    testWidgets('killed and opened again: goes on once the trip is read', (
      t,
    ) async {
      GuestNames.instance.clearForTest();
      await show(t);
      expect(phone.points, isEmpty);
      expect(phone.watching, isFalse);
      read('trp_1');
      await settle(t);
      expect(on(t), isTrue);
      expect(phone.points, hasLength(1));
      await end(t);
    });

    testWidgets('killed and opened again on a guest\'s ride: never', (t) async {
      GuestNames.instance.clearForTest();
      await show(t);
      read('trp_1', guest: 'Sara');
      await show(t);
      await wait(t, 20);
      expect(phone.points, isEmpty);
      expect(phone.watching, isFalse);
      await end(t);
    });
  });

  group('off by hand', () {
    setUp(() => answered('yes'));

    testWidgets('off for that ride, also after another app and a restart; the '
        'next ride is on', (t) async {
      await show(t);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isFalse);
      expect(phone.watching, isFalse);
      go(t, leave);
      go(t, back);
      await settle(t);
      expect(on(t), isFalse);
      await show(t, phone.app(key: UniqueKey()));
      await wait(t, 20);
      expect(on(t), isFalse);
      expect(phone.points, hasLength(1));
      await show(t, phone.app(trip: 'trp_2', key: UniqueKey()));
      expect(on(t), isTrue);
      expect(phone.asked, 0);
      await end(t);
    });

    testWidgets('off and on again on the same ride', (t) async {
      await show(t);
      await t.tap(toggle);
      await settle(t);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isTrue);
      expect(await ShareLocationMemory.offTripId(), isNull);
      await end(t);
    });
  });

  // Owner 2026-12-25 ("Share location allways on by default"): off is only
  // right after his own touch, his own no, a missing permission or a guest.
  group('never off by itself on an own ride', () {
    // T20 (4): there is no question to close now: on from the start.
    testWidgets('the phone\'s question closed without an answer: nothing is '
        'shared, not asked again by itself, also after a restart; the next '
        'ride shows the line; a tap asks', (t) async {
      phone
        ..allowed = false
        ..allowsWhenAsked = false;
      await show(t);
      await wait(t, 10);
      expect(phone.phoneAsked, 1);
      expect(on(t), isFalse);
      expect(phone.points, isEmpty);
      await end(t);
      await show(t, phone.app(key: UniqueKey()));
      await wait(t, 10);
      expect(phone.phoneAsked, 1);
      await show(t, phone.app(trip: 'trp_2', key: UniqueKey()));
      expect(phone.phoneAsked, 1);
      expect(find.text('Location access is off'), findsOneWidget);
      phone.allowsWhenAsked = true;
      await t.tap(toggle);
      await settle(t);
      expect(phone.phoneAsked, 2);
      expect(on(t), isTrue);
      expect(phone.asked, 0);
      await end(t);
    });

    testWidgets('a "no" kept by the version that also took a swipe for a no: '
        'on, no question', (t) async {
      answered('no');
      await show(t);
      expect(phone.asked, 0);
      expect(on(t), isTrue);
      expect(phone.points, hasLength(1));
      await end(t);
    });

    testWidgets('indoors, the first place takes long: the switch is on from '
        'the start, and a tap turns it off', (t) async {
      answered('yes');
      phone.finding = Completer<void>();
      await show(t);
      expect(on(t), isTrue);
      expect(phone.points, isEmpty);
      await t.tap(toggle);
      await settle(t);
      expect(on(t), isFalse);
      phone.finding!.complete();
      await wait(t, 20);
      expect(on(t), isFalse);
      expect(phone.points, isEmpty);
      await end(t);
    });

    testWidgets('after a restart, before the trip is read: on, but nothing '
        'goes out; a guest\'s ride then has none', (t) async {
      answered('yes');
      GuestNames.instance.clearForTest();
      await show(t);
      expect(on(t), isTrue);
      await wait(t, 20);
      expect(phone.watching, isFalse);
      expect(phone.bodies, isEmpty);
      read('trp_1');
      await wait(t, 9);
      expect(on(t), isTrue);
      expect(phone.points, isNotEmpty);
      await end(t);
    });

    testWidgets('one "not active" from the server while the driver still '
        'comes (another driver took the ride): on again by itself', (t) async {
      answered('yes');
      await show(t);
      phone
        ..status = 409
        ..reason = 'live_location_not_active';
      await wait(t, 9);
      phone.status = 200;
      final sent = phone.points.length;
      expect(on(t), isTrue);
      await wait(t, 20);
      expect(on(t), isTrue);
      expect(phone.points.length, greaterThan(sent));
      await end(t);
    });

    testWidgets('the same with the phone locked', (t) async {
      answered('yes');
      await show(t);
      go(t, leave);
      phone
        ..status = 409
        ..reason = 'live_location_not_active';
      await wait(t, 9);
      phone.status = 200;
      final sent = phone.points.length;
      await wait(t, 30);
      expect(phone.watching, isTrue);
      expect(phone.points.length, greaterThan(sent));
      expect(phone.watches.any((w) => w.startedAway), isFalse);
      await end(t);
    });

    testWidgets('locked, one refusal now and then: never counted together', (
      t,
    ) async {
      answered('yes');
      await show(t);
      go(t, leave);
      for (var i = 0; i < 4; i++) {
        phone
          ..status = 409
          ..reason = 'live_location_not_active';
        await wait(t, 9);
        phone.status = 200;
        await wait(t, 30);
      }
      expect(phone.watching, isTrue);
      await end(t);
    });

    testWidgets('switched off right after a "not active": stays off', (
      t,
    ) async {
      answered('yes');
      await show(t);
      phone
        ..status = 409
        ..reason = 'live_location_not_active';
      await wait(t, 9);
      phone.status = 200;
      await t.tap(toggle);
      await settle(t);
      final sent = phone.points.length;
      await wait(t, 40);
      expect(on(t), isFalse);
      expect(phone.points, hasLength(sent));
      await end(t);
    });

    testWidgets('the zone said off once: there again when the app is opened', (
      t,
    ) async {
      answered('yes');
      await show(t);
      phone
        ..status = 409
        ..reason = 'live_location_off';
      await wait(t, 9);
      expect(toggle, findsNothing);
      phone.status = 200;
      go(t, leave);
      go(t, back);
      await wait(t, 9);
      expect(on(t), isTrue);
      expect(phone.watching, isTrue);
      await end(t);
    });

    testWidgets('a second page for the same ride: it takes over at once, one '
        'sender; the first one goes on when it closes', (t) async {
      answered('yes');
      await show(t, phone.app(key: const Key('a')));
      await show(
        t,
        phone.app(
          key: const Key('a'),
          more: [phone.tools(key: const Key('b'))],
        ),
      );
      expect(t.widget<Switch>(toggle.last).value, isTrue);
      expect(phone.watches.last.running, isTrue);
      await wait(t, 20);
      expect(phone.watches.where((w) => w.running), hasLength(1));
      expect(phone.watches.last.running, isTrue);
      // Both are built again and again: the page on top keeps it.
      final starts = phone.watches.fold(0, (n, w) => n + w.starts);
      for (var i = 0; i < 3; i++) {
        await show(
          t,
          phone.app(
            key: const Key('a'),
            more: [phone.tools(key: const Key('b'))],
          ),
        );
      }
      expect(phone.watches.last.running, isTrue);
      expect(phone.watches.fold(0, (n, w) => n + w.starts), starts);
      await show(t, phone.app(key: const Key('a')));
      await wait(t, 9);
      expect(on(t), isTrue);
      expect(phone.watches.where((w) => w.running), hasLength(1));
      await end(t);
    });

    testWidgets('the zone said off once, the app stays open: asked quietly '
        'with no place and no GPS, then on again', (t) async {
      answered('yes');
      await show(t);
      phone
        ..status = 409
        ..reason = 'live_location_off';
      await wait(t, 9);
      expect(phone.watching, isFalse);
      final from = phone.bodies.length;
      await wait(t, 60);
      final asked = phone.bodies.skip(from).toList();
      expect(asked.length, inInclusiveRange(4, 7));
      expect(asked.every((b) => b['sharing'] == false), isTrue);
      expect(asked.any((b) => b.containsKey('lat')), isFalse);
      go(t, leave);
      await settle(t);
      final away = phone.bodies.length;
      await wait(t, 30);
      expect(phone.bodies, hasLength(away));
      go(t, back);
      await wait(t, 12);
      phone.status = 200;
      await wait(t, 20);
      expect(on(t), isTrue);
      expect(phone.watching, isTrue);
      await end(t);
    });

    testWidgets('put away and opened many times, also very fast: on', (
      t,
    ) async {
      answered('yes');
      await show(t);
      for (var i = 0; i < 5; i++) {
        go(t, leave);
        if (i.isOdd) await wait(t, 3);
        go(t, back);
        if (i > 2) await wait(t, 2);
      }
      await wait(t, 9);
      expect(on(t), isTrue);
      expect(phone.watches.where((w) => w.running), hasLength(1));
      await end(t);
    });
  });

  testWidgets('never on two rides at once: the second waits; by hand it takes '
      'over', (t) async {
    answered('yes');
    await show(t, phone.app(key: const Key('a')));
    final both = phone.app(
      key: const Key('a'),
      more: [phone.tools(trip: 'trp_2', key: const Key('b'))],
    );
    await show(t, both);
    await wait(t, 20);
    expect(phone.watches.where((w) => w.running), hasLength(1));
    expect(
      {for (final p in phone.points) p['path']},
      {'/api/v1/trips/trp_1/live-location'},
    );
    await t.tap(toggle.last);
    await settle(t);
    final from = phone.points.length;
    await wait(t, 20);
    expect(phone.watches.where((w) => w.running), hasLength(1));
    expect(
      {for (final p in phone.points.skip(from)) p['path']},
      {'/api/v1/trips/trp_2/live-location'},
    );
    await end(t);
  });

  group('the sign-in runs out while the app is away', () {
    Future<({List<String> calls, bool stopped})> run(
      WidgetTester t, {
      required int refresh,
    }) async {
      final calls = <String>[];
      final tokens = MemoryTokenStore();
      await tokens.save(access: 'old', refresh: 'r1');
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        tokens: tokens,
        client: MockClient((r) async {
          calls.add(r.url.path.split('/').last);
          if (r.url.path.endsWith('/auth/refresh')) {
            return http.Response(
              jsonEncode({'accessToken': 'new', 'refreshToken': 'r2'}),
              refresh,
            );
          }
          return r.headers['Authorization'] == 'Bearer new'
              ? http.Response('{}', 200)
              : http.Response('{"code":"unauthorized"}', 401);
        }),
      );
      var stopped = false;
      final sender = liveLocationSenders(api)(
        tripId: 'trp_1',
        every: const Duration(seconds: 8),
        position: () async => const GeoPoint(59.33, 18.06),
        accuracyMeters: () => 5,
        onStopped: (_) => stopped = true,
      )..start();
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      await sender.stop(tellServer: false);
      return (calls: calls, stopped: stopped);
    }

    testWidgets('refreshed once, the point goes out, it goes on', (t) async {
      final r = await run(t, refresh: 200);
      expect(r.calls.take(3), ['live-location', 'refresh', 'live-location']);
      expect(r.calls.where((c) => c == 'refresh'), hasLength(1));
      expect(r.calls.length, greaterThan(8));
      expect(r.stopped, isFalse);
    });

    testWidgets('refused: stops, no loop', (t) async {
      final r = await run(t, refresh: 401);
      expect(r.calls, ['live-location', 'refresh']);
      expect(r.stopped, isTrue);
    });

    testWidgets('the server cannot answer the refresh: tried again at the '
        'normal pace', (t) async {
      final r = await run(t, refresh: 503);
      expect(r.stopped, isFalse);
      expect(r.calls.length, inInclusiveRange(12, 18));
    });
  });
}
