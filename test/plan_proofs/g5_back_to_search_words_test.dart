import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Row L-BACK-TO-SEARCH-WORDS (session G, G5): a ride that goes back to the
/// search, or gets another driver, while the app never saw a cancel says
/// neutral words; never "finding another one" when one is found already.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const rideId = 'g5-ride';
  const ali = MatchedDriver(id: 'drv-ali', firstName: 'Ali');
  const sara = MatchedDriver(id: 'drv-sara', firstName: 'Sara');

  const neutralTitle = 'Finding you a new driver';
  const changedTitle = 'Your driver changed';
  const changedBody = 'Ali can no longer drive you. Sara accepted your ride.';

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.driverArriving, id: rideId)
      ..authoritativeVersion = 4;
  });

  Future<_Feed> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final feed = _Feed();
    addTearDown(feed.dispose);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('home')),
      ),
    );
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => WaitingForDriver(
            pickupAddress: 'Sveavägen 1',
            destinationAddress: 'Hornsgatan 2',
            pickupPosition: const LatLng(59.34, 18.05),
            destinationPosition: const LatLng(59.31, 18.04),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Apple Pay',
            driver: ali,
            rideId: rideId,
            realtime: feed,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return feed;
  }

  RideRealtimeEvent event(
    RideStatus status, {
    MatchedDriver? driver,
    RealtimeKind? kind,
    Map<String, Object?> extra = const {},
  }) => RideRealtimeEvent(
    tripId: rideId,
    status: status,
    sequence: 5,
    version: 5,
    driver: driver,
    kind: kind,
    payload: {wholeProjectionKey: true, ...extra},
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('back to the search, no cancel seen: the neutral words', (
    tester,
  ) async {
    final feed = await open(tester);
    feed.events.add(event(RideStatus.findingDriver));
    await settle(tester);
    expect(find.text(neutralTitle), findsOneWidget);
    expect(find.textContaining('cancelled'), findsNothing);
  });

  testWidgets('another driver by a plain read: "Your driver changed"', (
    tester,
  ) async {
    final feed = await open(tester);
    feed.events.add(
      event(
        RideStatus.driverArriving,
        driver: sara,
        kind: RealtimeKind.driverCancelled,
        extra: {driverChangeUnsureKey: true},
      ),
    );
    await settle(tester);
    expect(find.text(changedTitle), findsOneWidget);
    expect(find.text(changedBody), findsOneWidget);
    expect(find.textContaining('finding you another'), findsNothing);
    expect(find.textContaining('Finding you'), findsNothing);
  });

  testWidgets('another driver after a told cancel: never "finding another"', (
    tester,
  ) async {
    final feed = await open(tester);
    feed.events.add(
      event(
        RideStatus.driverArriving,
        driver: sara,
        kind: RealtimeKind.driverCancelled,
        extra: {driverCancelSaidKey: true},
      ),
    );
    await settle(tester);
    expect(find.text('Ali cancelled'), findsOneWidget);
    expect(find.text(changedBody), findsOneWidget);
    expect(find.textContaining('Finding you another'), findsNothing);
  });

  testWidgets('an admin move to another driver stays silent', (tester) async {
    final feed = await open(tester);
    feed.events.add(
      event(
        RideStatus.driverArriving,
        driver: sara,
        kind: RealtimeKind.driverCancelled,
        extra: {reassignedByKey: reassignedByAdmin},
      ),
    );
    await settle(tester);
    expect(find.text(changedTitle), findsNothing);
    expect(find.textContaining('cancelled'), findsNothing);
  });
}

class _Feed implements RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  @override
  bool get supportsRiderSignals => false;
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => events.stream;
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
  void dispose() => unawaited(events.close());
}
