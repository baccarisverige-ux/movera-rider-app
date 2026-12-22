// Found on rider main 02d22a97:
// - A trip that never had a time: "Driver is on the way", no minutes.
// - Pickup moved, no time sent: the card keeps the OLD time to the OLD
//   pickup, "Arrives in 5 min · 1.2 km" (not "0 min", not "on the way"):
//   the tracking keeps its last server ETA until a newer one comes
//   (driver_tracking_controller.dart _takeServerFacts; carriedSeconds).
//
// M32 step 1 (ORDERS-M, L-MOVED-ETA-JUMP, proof only): the server empties
// the trip's stored time and road when the pickup moves (server
// src/trips/service.ts:432-436, `eta: null`); the next ask or tick makes
// new ones. What does the rider's on-the-way card show while the trip
// comes with NO time?
//
// Pictures (build/m32/, copied to docs/proof/m32/): the card with a time,
// right after the move (no time sent), and a trip that never had one.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../ride_selection/real_fonts.dart';

class _Feed implements RideRealtime {
  final _events = StreamController<RideRealtimeEvent>.broadcast();
  int _sequence = 0;

  void add({
    RealtimeKind? kind,
    double? lat,
    double? lng,
    Map<String, Object?> payload = const {},
  }) {
    _sequence += 1;
    _events.add(
      RideRealtimeEvent(
        tripId: 'm32',
        status: RideStatus.driverArriving,
        sequence: _sequence,
        version: _sequence,
        kind: kind,
        driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
        latitude: lat,
        longitude: lng,
        locationAt: lat == null ? null : DateTime.now(),
        payload: payload,
      ),
    );
  }

  @override
  bool get supportsRiderSignals => false;

  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => _events.stream;

  @override
  Future<void> reconnectAndResync(String rideId) async {}

  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}

  @override
  void unsubscribe() {}

  @override
  void cancelRide() {}

  @override
  void researchAfterDriverCancel() {}

  @override
  void dispose() => unawaited(_events.close());
}

final _shot = GlobalKey();

Map<String, Object?> _eta(int seconds, int meters) => {
  'etaSeconds': seconds,
  'distanceMeters': meters,
  'target': 'pickup',
  'at': DateTime.now().toUtc().toIso8601String(),
  'source': 'osrm',
};

Future<_Feed> _pump(WidgetTester t) async {
  t.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 47)
    ..viewPadding = const FakeViewPadding(top: 47);
  addTearDown(t.view.reset);
  final feed = _Feed();
  addTearDown(feed.dispose);
  await t.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: WaitingForDriver(
          pickupAddress: 'Vasagatan 1',
          destinationAddress: 'Kungsgatan 2',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3326, 18.0649),
          rideType: 'Movera',
          price: 86,
          paymentMethod: 'Cash',
          rideId: 'm32',
          driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
          realtime: feed,
          persistRideSnapshot: false,
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  return feed;
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 450));
}

Future<void> _picture(WidgetTester t, String name) async {
  final boundary =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/m32/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

bool _shows(String text) =>
    find.text(text).evaluate().isNotEmpty ||
    find.textContaining(text).evaluate().isNotEmpty;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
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
  tearDown(() => L10n.use('en'));

  testWidgets(
    'a trip that never had a time: "Driver is on the way", no minutes',
    (t) async {
      final feed = await _pump(t);
      feed.add(lat: 59.34, lng: 18.05);
      await _settle(t);
      await _picture(t, 'never_a_time');
      expect(_shows('Driver is on the way'), isTrue);
      expect(_shows(' min'), isFalse);
      expect(_shows('0 min'), isFalse);
    },
  );

  testWidgets('pickup moved, the trip comes with NO time: what stands where '
      'the minutes stood', (t) async {
    final feed = await _pump(t);
    // Before the move: the server's time to the old pickup, 5 min, 1.2 km.
    feed.add(lat: 59.34, lng: 18.05, payload: {etaKey: _eta(250, 1234)});
    await _settle(t);
    await _picture(t, 'with_time_before_move');
    expect(_shows('Arrives in 5 min · 1.2 km'), isTrue);

    // The move: the server empties the time (no eta on the trip).
    feed.add(
      kind: RealtimeKind.pickupMoved,
      payload: {
        pickupKey: {'address': 'Vasagatan 9', 'lat': 59.3302, 'lng': 18.069},
      },
    );
    await _settle(t);
    // The next fix, still without a time (the road answer is not back).
    feed.add(lat: 59.341, lng: 18.051);
    await _settle(t);
    await _picture(t, 'no_time_after_move');
    final oldTimeStays = _shows('Arrives in 5 min · 1.2 km');
    final onTheWay = _shows('Driver is on the way');
    final zero = _shows('0 min');
    // ignore: avoid_print
    print(
      'M32 after the move, no time sent: old "5 min · 1.2 km" shown = '
      '$oldTimeStays, "Driver is on the way" = $onTheWay, "0 min" = $zero',
    );
    expect(zero, isFalse, reason: 'no "0 min"');
    // Found on 02d22a97: the OLD time to the OLD pickup stays (the
    // tracking keeps its last server ETA until a newer one arrives;
    // driver_tracking_controller.dart _takeServerFacts / carriedSeconds).
    expect(oldTimeStays, isTrue);
    expect(onTheWay, isFalse);
  });
}
