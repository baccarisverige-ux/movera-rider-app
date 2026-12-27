// Owner 2026-12-24: "Share your location" on the real ride page and the real
// phone stream: asked once with a driver on the way, on by itself after yes,
// making room for the driver's arrival, the trip and a cancel, and gone (with
// the phone's stream, so with the notice and the blue indicator) at pickup.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/location/ride_position_stream.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/presentation/share_location_sheet.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../zone_config/zone_config_fakes.dart';

class _Gps extends GeolocatorPlatform {
  int asked = 0;
  int opened = 0;
  bool allowed = true;
  bool precise = true;

  @override
  Future<LocationPermission> checkPermission() async =>
      allowed ? LocationPermission.whileInUse : LocationPermission.denied;
  @override
  Future<LocationPermission> requestPermission() async {
    asked++;
    allowed = true;
    return LocationPermission.whileInUse;
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      precise ? LocationAccuracyStatus.precise : LocationAccuracyStatus.reduced;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Future.error(TimeoutException('no place'));
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    opened++;
    return StreamController<Position>().stream.asBroadcastStream();
  }
}

class _FailsFirst implements RiderConfigRepository {
  _FailsFirst(this.good);
  final RiderConfigRepository good;
  bool works = false;
  @override
  Future<RiderAppConfig> current() => works ? good.current() : _no();
  @override
  Future<RiderAppConfig> forZone(String zoneId) =>
      works ? good.forZone(zoneId) : _no();
  Future<RiderAppConfig> _no() async => throw StateError('no network');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sheet = find.byType(ShareLocationSheet);
  final toggle = find.byKey(
    const Key('share-location-switch'),
    skipOffstage: false,
  );
  late _Gps gps;
  late RiderConfigRepository savedConfig;
  late GlobalKey<NavigatorState> nav;
  MockRideRealtime live() => AppScope.instance.rideRealtime as MockRideRealtime;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    GuestNames.instance.clearForTest();
    GeolocatorPlatform.instance = gps = _Gps();
    savedConfig = AppScope.instance.riderConfig;
    AppScope.instance.riderConfig = EditedZoneConfigs({
      'Z001': {
        'liveLocation': {
          'share': true,
          'adjustPickupMeters': 0,
          'sendEverySeconds': 8,
        },
      },
    });
  });
  tearDown(() {
    AppScope.instance.riderConfig = savedConfig;
    RiderModeration.current.value = RiderModeration.none;
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> ride(
    WidgetTester t,
    String trip, {
    String? guest,
    bool read = true,
    List<AppLifecycleState> before = const [],
    RideStatus status = RideStatus.driverAssigned,
    bool overlay = false,
  }) async {
    if (read) {
      GuestNames.instance.readTrip({'tripId': trip, 'guestName': ?guest});
    }
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle)
      ..restoreFromBackend(status, id: trip);
    nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold()));
    for (final s in before) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const WaitingForDriver(
            pickupAddress: 'A',
            destinationAddress: 'B',
            pickupPosition: LatLng(59.3293, 18.0686),
            destinationPosition: LatLng(59.3326, 18.0649),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Apple Pay',
          ),
        ),
      ),
    );
    await t.pump();
    if (overlay) {
      unawaited(
        showModalBottomSheet<void>(
          context: nav.currentContext!,
          builder: (_) => const Text('chat'),
        ),
      );
    }
    live().emit(status);
    await settle(t);
  }

  Future<void> end(WidgetTester t) async {
    live().holdAssignment();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    live().holdAssignment();
    expect(RidePositionStream.running, isNull);
  }

  // T20 (4) (owner 27 Dec, option B): no question; on from the start.
  testWidgets('a driver comes: no question, on; the next ride is on too', (
    t,
  ) async {
    await ride(t, 'always-1');
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    expect(RidePositionStream.running, isNotNull);
    await end(t);
    await ride(t, 'always-2');
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    await end(t);
  });

  testWidgets('another sheet is open when the driver accepts (chat, call): '
      'no question, on', (t) async {
    await ride(t, 'busy-1', overlay: true);
    nav.currentState!.pop();
    await settle(t);
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    await end(t);
  });

  testWidgets('the app is updated in the middle of a ride, the driver already '
      'waits: no question, on', (t) async {
    await ride(t, 'late-1', status: RideStatus.driverWaiting);
    await settle(t);
    if (find.byType(DriverArrivedSheet).evaluate().isNotEmpty) {
      nav.currentState!.pop();
      await settle(t);
    }
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    await end(t);
  });

  // T20 (4) (owner 27 Dec, "all places on"): with no zone value the
  // fallback is on; the server still has the last word on each point.
  testWidgets('the zone\'s settings cannot be read when the page opens: on '
      'by the fallback, and still on once they are read', (t) async {
    final good = AppScope.instance.riderConfig;
    final flaky = _FailsFirst(good);
    AppScope.instance.riderConfig = flaky;
    await ride(t, 'zone-1');
    expect(t.widget<Switch>(toggle).value, isTrue);
    flaky.works = true;
    await t.pump(const Duration(seconds: 11));
    await settle(t);
    expect(t.widget<Switch>(toggle).value, isTrue);
    expect(RidePositionStream.running, isNotNull);
    await end(t);
  });

  testWidgets('without the phone\'s permission: no question of ours, the '
      'phone asks once', (t) async {
    gps.allowed = false;
    await ride(t, 'perm-1');
    expect(sheet, findsNothing);
    expect(gps.asked, 1);
    expect(RidePositionStream.running, isNotNull);
    await end(t);
  });

  // T20 (4): these cases were about the question on the page; there is no
  // question now, so each checks the new rule for the same case.
  testWidgets('an old "Not now": no question; it only stops the phone\'s own '
      'question by itself; the switch says location access is off', (t) async {
    SharedPreferences.setMockInitialValues({
      ShareLocationMemory.answerKey: 'not_now',
    });
    gps.allowed = false;
    await ride(t, 'no-1');
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(sheet, findsNothing);
    expect(gps.asked, 0);
    expect(gps.opened, 0);
    expect(t.widget<Switch>(toggle).value, isFalse);
    await end(t);
    await ride(t, 'no-2');
    expect(sheet, findsNothing);
    expect(gps.asked, 0);
    await end(t);
  });

  testWidgets('nothing to close without a button: no question on any ride, '
      'on from the start', (t) async {
    await ride(t, 'swipe-1');
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    await end(t);
    await ride(t, 'swipe-2');
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    await end(t);
  });

  testWidgets('the driver arrives: his sheet, no share question before or '
      'after it, nothing kept as an answer', (t) async {
    await ride(t, 'arrives-1');
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    live().emit(RideStatus.driverWaiting);
    await settle(t);
    await settle(t);
    expect(find.byType(DriverArrivedSheet), findsOneWidget);
    expect(sheet, findsNothing);
    nav.currentState!.pop();
    await settle(t);
    await t.pump(const Duration(seconds: 3));
    await settle(t);
    expect(sheet, findsNothing);
    expect(await ShareLocationMemory.answer(), isNull);
    await end(t);
  });

  testWidgets('the trip starts: no question, nothing kept as an answer', (
    t,
  ) async {
    await ride(t, 'starts-1');
    live().emit(RideStatus.tripStarted);
    await settle(t);
    expect(sheet, findsNothing);
    expect(await ShareLocationMemory.answer(), isNull);
    await t.pump(const Duration(seconds: 5));
    expect(sheet, findsNothing);
    await end(t);
  });

  for (final status in [
    RideStatus.tripStarted,
    RideStatus.cancelledByRider,
    RideStatus.noShow,
  ]) {
    testWidgets('${status.name}: the phone\'s stream ends, also with the app '
        'away and nothing drawn', (t) async {
      SharedPreferences.setMockInitialValues({
        ShareLocationMemory.answerKey: 'yes',
      });
      await ride(t, 'stop-${status.name}');
      expect(RidePositionStream.running, isNotNull);
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump(const Duration(seconds: 20));
      expect(RidePositionStream.running, isNotNull, reason: 'goes on');
      expect(t.binding.framesEnabled, isFalse);
      live().emit(status);
      await t.pump(const Duration(seconds: 9));
      expect(RidePositionStream.running, isNull);
      for (final s in const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(t);
      await end(t);
    });
  }

  const away = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const front = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  testWidgets('the driver accepts (or a booked ride goes live) while the app '
      'is locked or closed: nothing starts there; the moment the rider opens '
      'it, it starts by itself', (t) async {
    SharedPreferences.setMockInitialValues({
      ShareLocationMemory.answerKey: 'yes',
    });
    await ride(t, 'opens-1', before: away);
    await t.pump(const Duration(minutes: 2));
    expect(gps.opened, 0, reason: 'neither phone allows a start from there');
    for (final s in front) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t);
    expect(gps.opened, 1);
    expect(RidePositionStream.running, isNotNull);
    expect(sheet, findsNothing);
    expect(t.widget<Switch>(toggle).value, isTrue);
    await end(t);
  });

  testWidgets('Precise Location is off: the card says so in the words the app '
      'has; on again, the line goes', (t) async {
    SharedPreferences.setMockInitialValues({
      ShareLocationMemory.answerKey: 'yes',
    });
    gps.precise = false;
    final line = find.text('Precise location is off', skipOffstage: false);
    await ride(t, 'precise-1');
    expect(t.widget<Switch>(toggle).value, isTrue);
    expect(line, findsOneWidget);
    gps.precise = true;
    await t.pump(const Duration(seconds: 9));
    await settle(t);
    expect(line, findsNothing);
    await end(t);
  });

  testWidgets('the account is blocked while it is on: stops', (t) async {
    SharedPreferences.setMockInitialValues({
      ShareLocationMemory.answerKey: 'yes',
    });
    await ride(t, 'blocked-1');
    expect(RidePositionStream.running, isNotNull);
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.paused,
    );
    await t.pump(const Duration(seconds: 9));
    await settle(t);
    expect(RidePositionStream.running, isNull);
    await end(t);
  });

  testWidgets('a guest\'s ride, or one not read yet: no question, no stream', (
    t,
  ) async {
    await ride(t, 'guest-1', guest: 'Sara');
    expect(sheet, findsNothing);
    await end(t);
    await ride(t, 'unread-1', read: false);
    expect(sheet, findsNothing);
    expect(gps.opened, 0);
    await end(t);
  });

  testWidgets('off by hand, then another driver takes the same ride: still '
      'off for that ride', (t) async {
    SharedPreferences.setMockInitialValues({
      ShareLocationMemory.answerKey: 'yes',
    });
    await ShareLocationMemory.rememberOff('again-1');
    await ShareLocationMemory.forget();
    await ride(t, 'again-1');
    expect(t.widget<Switch>(toggle).value, isFalse);
    await end(t);
  });
}
