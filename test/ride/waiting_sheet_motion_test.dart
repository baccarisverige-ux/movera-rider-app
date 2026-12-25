import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Driver on the way: low stop is one compact row, the full stop ends where
/// the content ends, and the recenter button rides on the sheet.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });

  const driver = MatchedDriver(
    id: 'd1',
    firstName: 'Johan',
    rating: 4.8,
    tripCount: 1685,
    vehicleMake: 'Volvo',
    vehicleModel: 'V60',
    vehicleColor: 'Grey',
    plate: 'MVR 771',
  );

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.driverAssigned,
      id: 'waiting-motion',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'Stockholm pickup',
          destinationAddress: 'Stockholm destination',
          pickupPosition: LatLng(59.3293, 18.0686),
          destinationPosition: LatLng(59.3326, 18.0649),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          driver: driver,
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // The demo driver feed assigns a driver after 25 s; let it run out.
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // The widget itself: its label is not found while it is faded to 0.
  final recenter = find.ancestor(
    of: find.byIcon(Icons.my_location_rounded),
    matching: find.byType(MoveraIconButton),
  );
  final safety = find.byKey(const ValueKey('trip-safety-button'));

  double sheetTop(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const ValueKey('waiting-panel'))).dy;

  /// Owner 2026-12-25: the closed sheet is lower, its middle is under the
  /// screen: a finger takes it at its head.
  Future<void> flick(WidgetTester tester, double dy) async {
    await tester.flingFrom(
      Offset(150, sheetTop(tester) + 14),
      Offset(0, dy),
      1500,
    );
    await settle(tester);
    await settle(tester);
  }

  // Owner 2026-12-25 (SPEC-DRIVER-HERE.md, point 4): the lowest stop is the
  // closed sheet, with the time, the driver and the plate.
  testWidgets('low stop shows the ETA, the driver and the plate', (
    tester,
  ) async {
    await open(tester);
    final closed = sheetTop(tester);
    await flick(tester, 400);
    expect(sheetTop(tester), closeTo(closed, 1));
    expect(find.byKey(const ValueKey('waiting-compact-row')), findsNothing);
    final card = find.byKey(const ValueKey('driver-on-way-card'));
    expect(
      find.descendant(of: card, matching: find.text('MVR 771')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Johan')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('here-head')).hitTestable(), findsOne);
    // Nothing of the card is cut by the screen edge.
    expect(tester.getBottomLeft(card).dy, lessThanOrEqualTo(844));

    // A touch on the head opens it.
    await tester.tapAt(Offset(120, closed + 40));
    await settle(tester);
    expect(sheetTop(tester), lessThan(closed - 60));
    await close(tester);
  });

  testWidgets('full stop ends where the content ends', (tester) async {
    await open(tester);
    final middle = sheetTop(tester);
    await flick(tester, -500);
    final full = sheetTop(tester);
    expect(full, lessThan(middle));
    // Not pinned under the status bar: the map still shows above it. Owner
    // 2026-12-25 (points 1 and 21): 8 points under what a touch reaches of
    // the finer Safety Kit button.
    expect(full, greaterThanOrEqualTo(tester.getRect(safety).bottom + 8));
    // No room under the Safety Kit button: the recenter button is gone (#873),
    // and the Safety Kit button can still be tapped.
    expect(recenter, findsNothing);
    expect(safety.hitTestable(), findsOneWidget);
    await flick(tester, 400);
    expect(recenter.hitTestable(), findsOneWidget);
    await close(tester);
  });

  testWidgets('recenter button fades out before it goes, and never jumps', (
    tester,
  ) async {
    await open(tester);
    expect(recenter.hitTestable(), findsOneWidget);
    double fade() => tester
        .widget<Opacity>(
          find.ancestor(of: recenter, matching: find.byType(Opacity)).first,
        )
        .opacity;
    final gone = <bool>[];
    // Slowly up to the full stop and down again, looked at in every frame.
    for (final step in [-4.0, 4.0]) {
      final finger = await tester.startGesture(
        Offset(195, sheetTop(tester) + 20),
      );
      Rect? last = tester.any(recenter) ? tester.getRect(recenter) : null;
      var lastFade = last == null ? 0.0 : fade();
      var lastSheet = sheetTop(tester);
      for (var i = 0; i < 100; i++) {
        await finger.moveBy(Offset(0, step));
        await tester.pump(const Duration(milliseconds: 16));
        final sheet = sheetTop(tester);
        final kit = tester.getRect(safety);
        expect(safety.hitTestable(), findsOneWidget);
        final now = tester.any(recenter) ? tester.getRect(recenter) : null;
        final nowFade = now == null ? 0.0 : fade();
        // It comes and goes while it cannot be seen.
        if ((now == null) != (last == null)) {
          expect(math.max(lastFade, nowFade), 0);
        }
        if (now != null) {
          expect(now.top - kit.bottom, greaterThanOrEqualTo(8));
          expect(now.bottom, lessThan(sheet));
        }
        if (now != null && last != null) {
          // Never further than the sheet itself moved.
          expect(
            (now.top - last.top).abs(),
            lessThanOrEqualTo((sheet - lastSheet).abs() + 0.01),
          );
        }
        last = now;
        lastFade = nowFade;
        lastSheet = sheet;
      }
      gone.add(last == null);
      await finger.up();
      if (step > 0) await settle(tester);
    }
    expect(gone, [true, false], reason: 'gone at the top, back lower down');
    await close(tester);
  });

  testWidgets('recenter button rides on top of the sheet', (tester) async {
    await open(tester);
    // Held a little above the closed stop, then let go.
    final finger = await tester.startGesture(
      Offset(150, sheetTop(tester) + 14),
    );
    for (var i = 0; i < 12; i++) {
      await finger.moveBy(const Offset(0, -4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final before = tester.getBottomLeft(recenter).dy;
    expect(before, lessThan(sheetTop(tester)));
    await finger.moveBy(const Offset(0, 40));
    await finger.up();
    await settle(tester);
    final after = tester.getBottomLeft(recenter).dy;
    expect(after, greaterThan(before));
    expect(after, lessThan(sheetTop(tester)));
    await close(tester);
  });
}
