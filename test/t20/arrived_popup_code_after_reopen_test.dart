import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../driver_here/here_stand.dart';

/// T20 (2) (owner 27 Dec; Rules plan/reports/OLD-DESIGN-PROOF-FABLE-
/// 2026-12-27.md row 2): the app is closed and opened again while the
/// driver waits. The "is here" pop-up opens from the saved status, before
/// the first live answer brings the code; the code row comes into the open
/// pop-up when the code arrives, as on the live road.
Future<void> frames(WidgetTester t, [int n = 14]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  HereStand.prepare();

  Future<HereFeed> open(WidgetTester t, {required bool reopen}) async {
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
    unawaited(SafetyController.shared.load());
    await t.pump(const Duration(seconds: 1));
    AppScope.instance.ride.restoreFromBackend(
      reopen ? RideStatus.driverWaiting : RideStatus.driverArriving,
      id: 'here-1',
    );
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          theme: moveraTheme().copyWith(platform: TargetPlatform.iOS),
          scrollBehavior: const MoveraScrollBehavior(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // ride_restore_coordinator.dart (reopen): the saved ride, no feed
          // of its own.
          home: const WaitingForDriver(
            pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
            destinationAddress: 'Odenplan 2, 113 22 Stockholm',
            pickupPosition: LatLng(59.3293, 18.0686),
            destinationPosition: LatLng(59.3326, 18.0649),
            rideType: 'Movera',
            price: 259,
            currency: 'SEK',
            paymentMethod: 'Cash',
            driver: hereDriver,
            persistRideSnapshot: false,
          ),
        ),
      ),
    );
    await frames(t);
    return feed;
  }

  Finder codeInPopup() => find.descendant(
    of: find.byType(DriverArrivedSheet),
    matching: find.textContaining('4821'),
  );

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 35));
  }

  testWidgets('reopened while the driver waits: the code comes into the '
      'open pop-up with the first live answer', (t) async {
    final feed = await open(t, reopen: true);
    expect(find.byType(DriverArrivedSheet), findsOneWidget);
    feed.add(RideStatus.driverWaiting, payload: hereWaiting());
    await frames(t);
    expect(find.byType(DriverArrivedSheet), findsOneWidget);
    expect(codeInPopup(), findsOneWidget);
    await close(t);
  });

  testWidgets('the live road: the driver arrives with the code', (t) async {
    final feed = await open(t, reopen: false);
    feed.add(RideStatus.driverArriving, etaSeconds: 240);
    await frames(t);
    feed.add(RideStatus.driverWaiting, payload: hereWaiting());
    await frames(t);
    expect(codeInPopup(), findsOneWidget);
    await close(t);
  });
}
