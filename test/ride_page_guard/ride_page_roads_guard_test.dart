import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_page_road.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../driver_here/here_stand.dart';
import '../rider_look/look_harness.dart';

/// T20 (3) (owner 27 Dec; Rules plan/reports/OLD-DESIGN-PROOF-FABLE-
/// 2026-12-27.md, job R-3): every road to the ride page, in every stage
/// and with data that comes late, draws ONE picture per stage
/// (`goldens/<stage>.png`). The first case of a stage is the stored picture;
/// every other case is compared with it and never written, so a road or a
/// late answer that draws another look is red.
///
/// Roads: live (the accept on the searching screen), reopen (the saved
/// ride) and booked (a ride booked ahead, its own feed). A tapped
/// notification opens the reopen road (ride_restore_gate.dart).
enum _Road { live, reopen, booked }

/// The code only: no waiting clock, which runs with the real time.
const _codeOnly = {
  pinRequiredKey: true,
  pickupPinKey: '4821',
  pinVerifiedKey: false,
};

RideSnapshot _saved(RideStatus status, MatchedDriver? driver) => RideSnapshot(
  status: status,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
  destinationAddress: 'Odenplan 2, 113 22 Stockholm',
  pickupLat: 59.3293,
  pickupLng: 18.0686,
  destinationLat: 59.3326,
  destinationLng: 18.0649,
  rideType: 'Movera',
  price: 259,
  currency: 'SEK',
  paymentMethod: 'Cash',
  rideId: 'here-1',
  driver: driver,
);

Future<void> _frames(WidgetTester t, [int n = 14]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  HereStand.prepare();

  /// Opens the page the way [road] does, with [saved] as the status the
  /// phone knows and [driver] as the driver it knows at that moment.
  Future<HereFeed> open(
    WidgetTester t,
    _Road road, {
    RideStatus saved = RideStatus.driverAssigned,
    MatchedDriver? driver = hereDriver,
  }) async {
    final feed = HereFeed();
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(402, 874)
      ..padding = const FakeViewPadding(top: 59, bottom: 34)
      ..viewPadding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(t.view.reset);
    final before = AppScope.instance.rideRealtime;
    AppScope.instance.rideRealtime = feed;
    addTearDown(() => AppScope.instance.rideRealtime = before);
    AppScope.instance.realtime.state = RealtimeState.connected;
    unawaited(SafetyController.shared.load());
    await t.pump(const Duration(seconds: 1));
    AppScope.instance.ride.restoreFromBackend(saved, id: 'here-1');
    final page = switch (road) {
      _Road.live => RidePageRoad.of(
        RidePageRoad.accepted(
          pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
          destinationAddress: 'Odenplan 2, 113 22 Stockholm',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3326, 18.0649),
          rideType: 'Movera',
          price: 259,
          moveraDiscountMinor: 0,
          currency: 'SEK',
          paymentMethod: 'Cash',
          walletAmountMinor: 0,
          notes: RideNotes.empty,
          stops: const [],
          driver: driver,
        ),
      ),
      _Road.reopen => RidePageRoad.of(_saved(saved, driver)),
      _Road.booked => RidePageRoad.booked(
        _saved(saved, driver),
        realtime: feed,
        hooks: const BookedRideHooks(),
      ),
    };
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(platform: TargetPlatform.iOS),
          scrollBehavior: const MoveraScrollBehavior(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // Still: a picture never catches an animation half-way.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: page,
        ),
      ),
    );
    await _frames(t);
    return feed;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 35));
    debugDisableShadows = true;
  }

  /// The stage's one picture. [first]: the case that stores it.
  Future<void> same(WidgetTester t, String stage, {required bool first}) async {
    for (final el in find.byType(Image).evaluate()) {
      await t.runAsync(() => precacheImage((el.widget as Image).image, el));
    }
    await precacheDrawings(t);
    await _frames(t, 4);
    final write = autoUpdateGoldenFiles;
    autoUpdateGoldenFiles = write && first;
    try {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$stage.png'),
      );
    } finally {
      autoUpdateGoldenFiles = write;
    }
    // Checks that need no picture.
    expect(find.byType(RiderInTripPanel), findsNothing);
    expect(t.takeException(), isNull);
  }

  void driverCardThere() =>
      expect(find.byKey(const ValueKey('driver-on-way-card')), findsOneWidget);

  // Stage 1: the driver is on the way.
  final arriving = <(String, Future<HereFeed> Function(WidgetTester))>[
    ('live', (t) => open(t, _Road.live)),
    ('reopen', (t) => open(t, _Road.reopen, saved: RideStatus.driverArriving)),
    ('live, driver late', (t) => open(t, _Road.live, driver: null)),
    (
      'reopen, saved without driver',
      (t) =>
          open(t, _Road.reopen, saved: RideStatus.driverArriving, driver: null),
    ),
  ];
  for (final (i, (name, opened)) in arriving.indexed) {
    testWidgets('arriving: $name', (t) async {
      debugDisableShadows = false;
      final feed = await opened(t);
      feed.add(RideStatus.driverArriving, etaSeconds: 240);
      await _frames(t);
      driverCardThere();
      await same(t, 'arriving', first: i == 0);
      await close(t);
    });
  }

  // Stage 2: the driver is here; the pop-up with the code.
  final here = <(String, Future<void> Function(WidgetTester))>[
    (
      'live: he arrives',
      (t) async {
        final feed = await open(t, _Road.live);
        feed.add(RideStatus.driverArriving, etaSeconds: 240);
        await _frames(t);
        feed.add(RideStatus.driverWaiting, payload: _codeOnly);
        await _frames(t);
      },
    ),
    (
      'reopen while he waits, the code late',
      (t) async {
        final feed = await open(
          t,
          _Road.reopen,
          saved: RideStatus.driverWaiting,
        );
        feed.add(RideStatus.driverWaiting, payload: _codeOnly);
        await _frames(t);
      },
    ),
  ];
  for (final (i, (name, steps)) in here.indexed) {
    testWidgets('here with the pop-up: $name', (t) async {
      debugDisableShadows = false;
      await steps(t);
      expect(
        find.descendant(
          of: find.byType(DriverArrivedSheet),
          matching: find.textContaining('4821'),
        ),
        findsOneWidget,
      );
      await same(t, 'here_popup', first: i == 0);
      await close(t);
    });
  }

  // Stage 3: on the trip (STEP-5-in-trip.png).
  Future<void> closePopup(WidgetTester t) async {
    final popup = find.byType(DriverArrivedSheet);
    if (popup.evaluate().isEmpty) return;
    Navigator.of(t.element(popup)).pop();
    await _frames(t);
  }

  final onTrip = <(String, Future<void> Function(WidgetTester))>[
    (
      'live: he waits, then the trip starts',
      (t) async {
        final feed = await open(t, _Road.live);
        feed.add(RideStatus.driverWaiting, payload: _codeOnly);
        await _frames(t);
        await closePopup(t);
        feed.add(RideStatus.tripInProgress);
        await _frames(t);
      },
    ),
    (
      'live: he arrives and starts at once',
      (t) async {
        final feed = await open(t, _Road.live);
        feed.add(RideStatus.tripInProgress);
        await _frames(t);
      },
    ),
    (
      'reopen on the trip',
      (t) async {
        final feed = await open(
          t,
          _Road.reopen,
          saved: RideStatus.tripInProgress,
        );
        feed.add(RideStatus.tripInProgress);
        await _frames(t);
      },
    ),
    (
      'booked, on the trip',
      (t) async {
        final feed = await open(
          t,
          _Road.booked,
          saved: RideStatus.tripInProgress,
        );
        feed.add(RideStatus.tripInProgress);
        await _frames(t);
      },
    ),
  ];
  for (final (i, (name, steps)) in onTrip.indexed) {
    testWidgets('on the trip: $name', (t) async {
      debugDisableShadows = false;
      await steps(t);
      driverCardThere();
      expect(find.text('Ride in progress'), findsOneWidget);
      await same(t, 'on_trip', first: i == 0);
      await close(t);
    });
  }
}
