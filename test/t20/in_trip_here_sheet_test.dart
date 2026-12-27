import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/driver_profile/application/driver_profile_data.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _driver = MatchedDriver(
  id: 'drv_1',
  firstName: 'Ali',
  rating: 4.92,
  tripCount: 1284,
  vehicleMake: 'Toyota',
  vehicleModel: 'Corolla',
  vehicleColor: 'Vit',
  plate: 'ABC 123',
  yearsOnMovera: 3,
);

const _profileJson = {
  'driverId': 'drv_1',
  'firstName': 'Ali',
  'verified': true,
  'photoUrl': null,
  'languages': ['sv', 'en'],
  'city': 'Stockholm',
  'sinceMonth': '2023-03',
  'years': 3,
  'tripCount': 1284,
  'rating': 4.8,
  'compliments': [
    {'code': 'great_service', 'count': 42},
    {'code': 'clean_car', 'count': 18},
  ],
  'milestones': [
    {'code': 'trips_1000', 'reachedAt': '2026-03'},
  ],
  'latestReview': {
    'text': 'Punktlig och trygg.',
    'name': 'Sara',
    'month': '2026-11',
  },
};

class _Feed extends RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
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
  void dispose() {}
}

Widget _app(Widget home, {bool reduceMotion = false}) => MediaQuery(
  data: MediaQueryData(
    size: const Size(390, 844),
    disableAnimations: reduceMotion,
  ),
  child: MoveraScreenUtilInit(
    builder: (_, __) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pumpWaiting(
  WidgetTester tester, {
  RideStatus status = RideStatus.driverAssigned,
  bool routeChange = true,
  _Feed? feed,
  MatchedDriver? driver = _driver,
}) async {
  _phone(tester);
  AppScope.instance.ride.restoreFromBackend(status, id: 'trp_1');
  await tester.pumpWidget(
    _app(
      WaitingForDriver(
        pickupAddress: 'Sveavägen 1',
        destinationAddress: 'Arlanda',
        pickupPosition: const LatLng(59.33, 18.07),
        destinationPosition: const LatLng(59.34, 18.06),
        rideType: 'Movera',
        price: 259,
        paymentMethod: 'cash',
        driver: driver,
        realtime: feed ?? _Feed(),
        routeChangeSupported: routeChange,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle(const Duration(milliseconds: 250));
}

/// T20 (owner 27 Dec, Rules plan/PRIORITY.md T20 (1); picture
/// plan/pictures/one-by-one/STEP-5-in-trip.png): after pickup the SAME
/// sheet as before it stays, with the head "Ride in progress" + the
/// destination and the trip card "To `destination`"; no code, share or
/// waiting rows. The older trip panel never shows.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
    MessagesRepository.clearAllSessions();
    DriverProfiles.clear();
    DriverProfiles.debugApi = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.staging.movera.example',
      ),
      client: MockClient(
        (_) async => http.Response(jsonEncode(_profileJson), 200),
      ),
    );
    DriverProfileSettings.current = DriverProfileSettings.defaults;
  });

  void expectStep5(WidgetTester tester) {
    expect(find.byType(RiderInTripPanel, skipOffstage: false), findsNothing);
    expect(find.text('ON TRIP', skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('here-head')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('here-head')),
        matching: find.text('Ride in progress'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('here-head')),
        matching: find.text('Arlanda'),
      ),
      findsOneWidget,
    );
    expect(find.text('To Arlanda', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const ValueKey('here-add-stop')), findsNothing);
    expect(find.byKey(const ValueKey('driver-on-way-card')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('here-pictures'), skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('trip-safety-row'), skipOffstage: false),
      findsOneWidget,
    );
    // No share, code or waiting rows.
    expect(
      find.byKey(const ValueKey('here-location'), skipOffstage: false),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('trip-pin-card'), skipOffstage: false),
      findsNothing,
    );
    expect(find.text('Share my location', skipOffstage: false), findsNothing);
  }

  testWidgets('opened on a trip: the here sheet in the STEP-5 look', (
    tester,
  ) async {
    await _pumpWaiting(tester, status: RideStatus.tripInProgress);
    expectStep5(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the driver waits, then the trip starts: the same sheet stays', (
    tester,
  ) async {
    final feed = _Feed();
    await _pumpWaiting(tester, status: RideStatus.driverWaiting, feed: feed);
    final arrivedPop = find.byKey(const ValueKey('driver-arrived-on-way'));
    if (arrivedPop.evaluate().isNotEmpty) {
      Navigator.of(tester.element(arrivedPop)).pop();
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('here-head')), findsOneWidget);
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.tripInProgress,
      id: 'trp_1',
    );
    feed.events.add(
      RideRealtimeEvent(
        tripId: 'trp_1',
        status: RideStatus.tripInProgress,
        sequence: 2,
        version: 2,
        driver: _driver,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expectStep5(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('near the destination: the same sheet, its own title', (
    tester,
  ) async {
    await _pumpWaiting(tester, status: RideStatus.approachingDropoff);
    expect(find.byType(RiderInTripPanel, skipOffstage: false), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('here-head')),
        matching: find.text('Approaching destination'),
      ),
      findsOneWidget,
    );
    expect(find.text('To Arlanda', skipOffstage: false), findsOneWidget);
  });

  testWidgets('the older panel\'s lines stay: a paused stop wait shows in '
      'the trip card', (tester) async {
    final feed = _Feed();
    await _pumpWaiting(tester, status: RideStatus.tripInProgress, feed: feed);
    expect(find.byKey(const ValueKey('in-trip-stop-paused')), findsNothing);
    feed.events.add(
      RideRealtimeEvent(
        tripId: 'trp_1',
        status: RideStatus.tripInProgress,
        sequence: 2,
        version: 2,
        driver: _driver,
        payload: const {wholeProjectionKey: true, stopAwayKey: true},
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(
      find.descendant(
        of: find.byType(HereTripCard),
        matching: find.byKey(const ValueKey('in-trip-stop-paused')),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Waiting time paused: your driver is away from the stop.'),
      findsOneWidget,
    );
  });

  testWidgets('without a driver card the trip can still be ended here', (
    tester,
  ) async {
    await _pumpWaiting(tester, status: RideStatus.tripInProgress, driver: null);
    expect(find.byType(RiderInTripPanel, skipOffstage: false), findsNothing);
    expect(
      find.byKey(const ValueKey('active-trip-cancel'), skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('End trip here', skipOffstage: false), findsOneWidget);
  });

  testWidgets('with a known arrival time the head still reads "Ride in '
      'progress" (boss Q1, 27 Dec)', (tester) async {
    final feed = _Feed();
    await _pumpWaiting(tester, status: RideStatus.tripInProgress, feed: feed);
    feed.events.add(
      RideRealtimeEvent(
        tripId: 'trp_1',
        status: RideStatus.tripInProgress,
        sequence: 2,
        version: 2,
        driver: _driver,
        latitude: 59.335,
        longitude: 18.065,
        etaSeconds: 600,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final head = find.byKey(const ValueKey('here-head'));
    expect(
      find.descendant(of: head, matching: find.text('Ride in progress')),
      findsOneWidget,
    );
    expect(find.textContaining('Arrive by'), findsNothing);
  });
}
