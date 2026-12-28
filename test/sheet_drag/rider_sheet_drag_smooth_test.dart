// job-rider-sheet-drag (owner 2026-12-03 "Yes, fix all"): the SEARCH and
// TRIP sheets follow the finger 1:1, never rebuild the whole screen while
// dragging, snap to 3 stops on SEARCH with a velocity snap, settle in under
// 350 ms, have a soft rubber edge, and the TRIP map reframes only once after
// the final settle. Built from the probe in
// Rules/plan/screens-2026-12-03-sheet/probe/.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/design_system/motion/movera_sheet_physics.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

import '../fixtures/fake_maps_platform.dart';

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

final _rebuilt = <String, int>{};
int _haptics = 0;
int _count(String type) => _rebuilt[type] ?? 0;

double _top(WidgetTester t, Key k) => t.getRect(find.byKey(k)).top;

/// Drags [total] px in [steps] frames of 16 ms from [start]; checks the
/// sheet follows the finger 1:1 inside its stops and counts screen rebuilds.
Future<void> _drag(
  WidgetTester t,
  Key sheet,
  Offset start,
  double total, {
  int steps = 12,
  String? screen,
  bool oneToOne = true,
}) async {
  final top0 = _top(t, sheet);
  final g = await t.startGesture(start);
  await t.pump(const Duration(milliseconds: 16));
  _rebuilt.clear();
  for (var i = 1; i <= steps; i++) {
    await g.moveBy(Offset(0, total / steps));
    await t.pump(const Duration(milliseconds: 16));
    if (oneToOne && i > 1) {
      // (the first move may be eaten by the touch slop)
      final moved = _top(t, sheet) - top0;
      expect(
        (moved - total * i / steps).abs(),
        lessThan(total.abs() / steps + 1),
        reason: 'sheet follows the finger 1:1 (frame $i)',
      );
    }
  }
  if (screen != null) {
    expect(
      _count(screen),
      0,
      reason: 'no whole-screen rebuild while dragging ($_rebuilt)',
    );
  }
  await g.up();
}

/// Pumps 16 ms frames until the sheet stops; returns the settle time.
Future<int> _settle(WidgetTester t, Key sheet) async {
  var last = _top(t, sheet);
  var still = 0;
  var lastMove = 0;
  for (var ms = 16; ms <= 1500; ms += 16) {
    await t.pump(const Duration(milliseconds: 16));
    final y = _top(t, sheet);
    if ((y - last).abs() > 0.05) {
      lastMove = ms;
      still = 0;
    } else if (++still > 6) {
      break;
    }
    last = y;
  }
  await _frames(t, 300);
  return lastMove;
}

/// Fable NO-GO 2026-12-03: real 16 ms frames only (one long pump hides a
/// spring that never gets back).
Future<void> _frames(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 16; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// A quick flick of [total] px at 1500 px/s: short enough that the nearest
/// stop is where it started, so only the velocity snap moves it on.
Future<void> _fling(WidgetTester t, Offset start, double total) async {
  await t.flingFrom(start, Offset(0, total), 1500);
}

/// Opens SEARCH at 390x844 (optionally with reduce motion).
Future<FindingDriverController> _openSearch(
  WidgetTester t, {
  bool reduce = false,
  double height = 844,
  Duration priceBumpAfter = const Duration(hours: 1),
}) async {
  t.view.physicalSize = Size(390, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  final server = InProcessMockClient();
  final api = ApiClient(client: server);
  final rt = MockRideRealtime(assignAfter: const Duration(days: 1), api: api);
  server.rides['probe'] = {
    'id': 'probe',
    'status': 'findingDriver',
    'version': 1,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
    'categoryId': 'economy',
    'paymentMethodId': 'cash',
  };
  AppScope.instance.ride
    ..rideId = 'probe'
    ..status = RideStatus.findingDriver
    ..suppressRestore = false
    ..authoritativeVersion = 1
    ..bookedCategoryId = 'economy'
    ..bookedPaymentMethodId = 'cash';
  final c = FindingDriverController(
    realtime: rt,
    api: api,
    priceBumpAfter: priceBumpAfter,
  );
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (_, _) => MaterialApp(
        navigatorKey: nav,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: const Scaffold(body: Text('h')),
      ),
    ),
  );
  unawaited(
    nav.currentState!.push(
      RideStageTransition(
        FindingDrivers(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Stockholm C',
          pickupPosition: const LatLng(59.1962, 17.6279),
          destinationPosition: const LatLng(59.33, 18.0587),
          rideType: 'Movera',
          price: 824,
          paymentMethod: 'Cash',
          realtime: rt,
          searchStartedAt: DateTime.now(),
          controller: c,
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      ),
    ),
  );
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    _rebuilt.clear();
    _haptics = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') _haptics++;
          return null;
        });
    debugOnRebuildDirtyWidget = (e, _) {
      final n = e.widget.runtimeType.toString();
      _rebuilt[n] = (_rebuilt[n] ?? 0) + 1;
    };
  });
  tearDown(() => debugOnRebuildDirtyWidget = null);

  testWidgets('SEARCH sheet: no screen rebuilds, 3 stops, velocity snap, '
      'quick settle, rubber edge', (t) async {
    final c = await _openSearch(t);
    const sk = ValueKey('finding-sheet-card');
    const screenH = 844.0;
    final stack = find.byKey(const ValueKey('finding-card-stack'));

    expect(_haptics, 0, reason: 'entering SEARCH (programmatic) = no haptic');

    // The 1 s search tick does not rebuild the whole screen.
    _rebuilt.clear();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(
      _count('FindingDrivers'),
      0,
      reason: 'tick rebuilt the screen $_rebuilt',
    );

    // Small stop: the top of the cards is on screen.
    final small = _top(t, sk);
    // Owner reference 2026-12-04: low stop = 34.0 % of the screen.
    expect(screenH - small, closeTo(screenH * 0.340, 1));
    expect(stack, findsOneWidget);

    // Slow drag up 1:1, no screen rebuild; released near the middle stop.
    await _drag(t, sk, Offset(195, small + 11), -170, screen: 'FindingDrivers');
    final settleMs = await _settle(t, sk);
    final half = _top(t, sk);
    expect(half, lessThan(small - 100), reason: 'landed on the half stop');
    expect(settleMs, lessThan(350), reason: 'settle took $settleMs ms');

    // Fling up from half goes to the next stop (full), not further.
    await _fling(t, Offset(195, half + 11), -50);
    await _settle(t, sk);
    final full = _top(t, sk);
    expect(full, lessThan(half - 100), reason: 'fling went to full');
    expect(full, greaterThanOrEqualTo(64), reason: 'never under the top bar');

    // Rubber edge at the top: gives 1-20 px, then springs back.
    final g = await t.startGesture(Offset(195, full + 11));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -20));
      await t.pump(const Duration(milliseconds: 16));
    }
    final over = full - _top(t, sk);
    expect(over, greaterThan(1), reason: 'soft edge, not a dead wall');
    expect(over, lessThanOrEqualTo(20), reason: 'rubber edge max 20 px');
    _haptics = 0;
    await g.up();
    await _frames(t, 1000);
    expect(
      _top(t, sk),
      closeTo(full, 0.5),
      reason: 'rubber edge springs back at real 16 ms frames',
    );
    expect(_haptics, 1, reason: 'one haptic per user release');

    // Fling down from full goes to half (the next stop), slow short drag
    // back goes to the nearest (half).
    await _fling(t, Offset(195, full + 11), 50);
    await _settle(t, sk);
    expect(
      _top(t, sk),
      closeTo(half, 0.6),
      reason: 'fling down → half (small $small half $half full $full)',
    );
    await _drag(t, sk, Offset(195, half + 11), 40, oneToOne: false);
    await _settle(t, sk);
    expect(_top(t, sk), closeTo(half, 0.6), reason: 'slow → nearest');
    await _fling(t, Offset(195, half + 11), 50);
    await _settle(t, sk);
    expect(_top(t, sk), closeTo(small, 0.6), reason: 'fling down → small');

    // Rubber edge at the bottom: back to the small stop at 16 ms frames.
    final g3 = await t.startGesture(Offset(195, small + 11));
    for (var i = 0; i < 10; i++) {
      await g3.moveBy(const Offset(0, 20));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_top(t, sk) - small, inInclusiveRange(1, 20));
    await g3.up();
    await _frames(t, 1000);
    expect(_top(t, sk), closeTo(small, 0.5), reason: 'bottom springs back');

    // A programmatic move (the collapse chevron after a drag up) gives no
    // haptic.
    await _drag(t, sk, Offset(195, small + 11), -170);
    await _frames(t, 600);
    _haptics = 0;
    await t.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
    await _frames(t, 1000);
    expect(_top(t, sk), closeTo(small, 0.5));
    expect(_haptics, 0, reason: 'animateTo is not a user landing');

    c.dispose();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('TRIP sheet: no screen rebuilds while dragging, the here '
      'spring, rubber edge, the map keeps its room', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(
      // T20 (owner 27 Dec): on the trip the same here sheet as before the
      // pickup, resting open (test/driver_here).
      RideStatus.tripInProgress,
      id: 'probe',
    );
    const d = MatchedDriver(id: 'a', firstName: 'Anna');
    await t.pumpWidget(
      MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'P',
          destinationAddress: 'D',
          pickupPosition: const LatLng(59.33, 18.07),
          destinationPosition: const LatLng(59.34, 18.06),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          driver: d,
          realtime: _Feed(),
        ),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    const sk = ValueKey<String>('waiting-sheet-card');
    final map = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_WaitingRideMap',
    );
    double clearance() => (t.widget(map) as dynamic).cameraBottomPadding;
    final mid = _top(t, sk);
    final clear0 = clearance();

    // Drag down to the closed stop (148 pt lower): 1:1; no screen rebuild, the map's camera room does not change
    // mid-drag (or during the settle).
    final g = await t.startGesture(Offset(195, mid + 11));
    await t.pump(const Duration(milliseconds: 16));
    _rebuilt.clear();
    for (var i = 1; i <= 12; i++) {
      await g.moveBy(const Offset(0, 12));
      await t.pump(const Duration(milliseconds: 16));
      if (i > 1) {
        expect((_top(t, sk) - mid - 12 * i).abs(), lessThan(26));
      }
      expect(clearance(), clear0, reason: 'map moved mid-drag');
    }
    // A pause mid-drag (finger still down) is not a settle.
    await _frames(t, 300);
    expect(clearance(), clear0, reason: 'map moved while the finger is down');
    expect(
      _count('WaitingForDriver'),
      0,
      reason: 'no whole-screen rebuild while dragging ($_rebuilt)',
    );
    await g.up();
    final ms = await _settle(t, sk);
    // T20: the here sheet's soft spring (SPEC-DRIVER-HERE, as before the
    // pickup), not the old trip panel's 0.3 s.
    expect(ms, lessThan(700), reason: 'settle took $ms ms');
    await _frames(t, 300);
    // T20: open and closed keep the same map room (the open sheet darkens
    // the map), as before the pickup.
    expect(clearance(), clear0, reason: 'map room kept after settle');

    // Back up to the middle, then the rubber edge at the very top.
    await _fling(t, Offset(195, _top(t, sk) + 11), -50);
    await _settle(t, sk);
    await _fling(t, Offset(195, _top(t, sk) + 11), -50);
    await _settle(t, sk);
    final full = _top(t, sk);
    expect(full, lessThan(mid - 20), reason: 'fling went up to full');
    final g2 = await t.startGesture(Offset(195, full + 11));
    for (var i = 0; i < 10; i++) {
      await g2.moveBy(const Offset(0, -20));
      await t.pump(const Duration(milliseconds: 16));
    }
    final over = full - _top(t, sk);
    expect(over, greaterThan(1), reason: 'soft edge, not a dead wall');
    expect(over, lessThanOrEqualTo(20));
    _haptics = 0;
    await g2.up();
    await _frames(t, 1000);
    expect(
      _top(t, sk),
      closeTo(full, 0.5),
      reason: 'TRIP top rubber edge springs back at 16 ms frames',
    );
    expect(_haptics, 1, reason: 'one haptic per user release');

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('physics: onLanded once per user release, never on animateTo; '
      'reduce motion = no rubber, no haptic', (t) async {
    var landed = 0;
    late MoveraSnapSheetPhysics physics;
    physics = MoveraSnapSheetPhysics(onLanded: () => landed++);
    final controller = SheetController();
    var reduced = false;
    Widget app() => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(400, 800),
          disableAnimations: reduced,
        ),
        child: NotificationListener<SheetNotification>(
          onNotification: (n) {
            if (n is SheetDragStartNotification) {
              physics.armForUserDrag(controller.metrics?.offset);
            } else if (n is SheetDragEndNotification ||
                n is SheetDragCancelNotification) {
              physics.armForRelease();
            }
            return false;
          },
          child: SheetViewport(
            child: Sheet(
              controller: controller,
              initialOffset: const SheetOffset.absolute(200),
              physics: physics,
              snapGrid: const SheetSnapGrid(
                snaps: [SheetOffset.absolute(200), SheetOffset.absolute(600)],
              ),
              child: const SizedBox(
                key: Key('s'),
                height: 624,
                child: ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(app());
    await _frames(t, 300);
    double top() => t.getRect(find.byKey(const Key('s'))).top;
    final rest = top();
    // A user drag + release: exactly one landing and one haptic.
    _haptics = 0;
    await t.timedDragFrom(
      Offset(200, rest + 20),
      const Offset(0, -150),
      const Duration(milliseconds: 600),
    );
    await _frames(t, 1000);
    expect(landed, 1);
    expect(_haptics, 1);
    // A programmatic move: none.
    controller.animateTo(
      const SheetOffset.absolute(200),
      duration: const Duration(milliseconds: 200),
    );
    await _frames(t, 1000);
    expect(top(), closeTo(rest, 0.5));
    expect(landed, 1, reason: 'animateTo is no user landing');
    expect(_haptics, 1);
    // Fable round 2: an animateTo that starts while the finger is still
    // down (only a drag START was sent) never lands either.
    final down = await t.startGesture(Offset(200, top() + 20));
    for (var i = 0; i < 4; i++) {
      await down.moveBy(const Offset(0, -12));
      await t.pump(const Duration(milliseconds: 16));
    }
    controller.animateTo(
      const SheetOffset.absolute(600),
      duration: const Duration(milliseconds: 200),
    );
    await _frames(t, 1000);
    expect(landed, 1, reason: 'animateTo during a drag is no landing');
    expect(_haptics, 1);
    await down.up();
    await _frames(t, 600);
    controller.animateTo(
      const SheetOffset.absolute(200),
      duration: const Duration(milliseconds: 200),
    );
    await _frames(t, 1000);
    expect(top(), closeTo(rest, 0.5));
    expect(physics.debugArmed, isFalse);
    // Reduce motion: hard wall, no haptic.
    reduced = true;
    physics = MoveraSnapSheetPhysics(
      onLanded: () => landed++,
      reduceMotion: () => reduced,
    );
    await t.pumpWidget(app());
    await _frames(t, 300);
    final g = await t.startGesture(Offset(200, top() + 20));
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(0, 20));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(top(), closeTo(rest, 0.5), reason: 'no rubber with reduce motion');
    _haptics = 0;
    await g.up();
    await _frames(t, 600);
    expect(_haptics, 0, reason: 'no haptic with reduce motion');
    // A real landing from one stop to the other: it lands (onLanded) but,
    // with reduce motion, gives no haptic.
    final landedBefore = landed;
    _haptics = 0;
    await t.timedDragFrom(
      Offset(200, top() + 20),
      const Offset(0, -300),
      const Duration(milliseconds: 600),
    );
    await _frames(t, 1000);
    expect(top(), lessThan(rest - 300), reason: 'reached the other stop');
    expect(landed, landedBefore + 1, reason: 'it did land');
    expect(_haptics, 0, reason: 'reduce motion: landing without haptic');

    // Not reduced: a drag that goes away and comes back to the same stop
    // (the sheet ends where it started) lands without a haptic.
    reduced = false;
    physics = MoveraSnapSheetPhysics(onLanded: () => landed++);
    await t.pumpWidget(app());
    await _frames(t, 300);
    final at = top();
    final back = await t.startGesture(Offset(200, at + 20));
    for (var i = 0; i < 4; i++) {
      await back.moveBy(const Offset(0, 15));
      await t.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 4; i++) {
      await back.moveBy(const Offset(0, -15));
      await t.pump(const Duration(milliseconds: 16));
    }
    await _frames(t, 300);
    expect(top(), closeTo(at, 0.5));
    final landedMoved = landed;
    _haptics = 0;
    await back.up();
    await _frames(t, 600);
    expect(landed, landedMoved + 1, reason: 'the release still lands');
    expect(_haptics, 0, reason: 'sheet did not move: no haptic');
  });

  Future<void> openTrip(
    WidgetTester t, {
    bool reduce = false,
    RideStatus status = RideStatus.tripInProgress,
  }) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(
      // Owner 2026-12-25: 34/60.2/86.8 % are the trip panel's stops; the
      // sheet before the pickup has its own.
      status,
      id: 'probe2',
    );
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: WaitingForDriver(
          pickupAddress: 'P',
          destinationAddress: 'D',
          pickupPosition: const LatLng(59.33, 18.07),
          destinationPosition: const LatLng(59.34, 18.06),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          driver: const MatchedDriver(id: 'a', firstName: 'Anna'),
          realtime: _Feed(),
        ),
      ),
    );
    await _frames(t, 1500);
  }

  const tripSheet = ValueKey<String>('waiting-sheet-card');
  dynamic tripState(WidgetTester t) =>
      t.state(find.byType(WaitingForDriver)) as dynamic;

  Future<void> tripToFull(WidgetTester t) async {
    for (var i = 0; i < 2; i++) {
      await _fling(t, Offset(195, _top(t, tripSheet) + 11), -50);
      await _frames(t, 1400);
    }
  }

  testWidgets('TRIP (Fable round 2): a body scroll released with the content '
      'scrolled clears "moving", and back afterwards gives no haptic but '
      'still reframes the map', (t) async {
    await openTrip(t, status: RideStatus.driverAssigned);
    final map = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_WaitingRideMap',
    );
    double clearance() => (t.widget(map) as dynamic).cameraBottomPadding;
    await tripToFull(t);
    final full = _top(t, tripSheet);
    final atFull = clearance();
    // Scroll the body 96 px (the sheet stays at full), release slowly.
    await t.timedDragFrom(
      Offset(195, full + 300),
      const Offset(0, -96),
      const Duration(milliseconds: 800),
    );
    await _frames(t, 800);
    expect(_top(t, tripSheet), closeTo(full, 0.5));
    expect(
      tripState(t).debugSheetMoving,
      isFalse,
      reason: 'finger-up clears moving even when the physics is skipped',
    );
    _haptics = 0;
    await t.binding.handlePopRoute();
    await _frames(t, 1500);
    expect(_haptics, 0, reason: 'back (animateTo) is no user landing');
    // Owner 2026-12-25: the open sheet darkens the map, which always keeps
    // the room of the closed one.
    expect(clearance(), atFull);
    expect(_top(t, tripSheet), greaterThan(full + 300), reason: 'closed');
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('TRIP: content is measured only at rest (never while the '
      'sheet is on its way)', (t) async {
    await openTrip(t, status: RideStatus.driverAssigned);
    await tripToFull(t);
    final s = tripState(t);
    final real = s.debugHereOpen as double?;
    expect(real, isNotNull);
    // Back starts a programmatic move down; mid-way nothing is measured.
    await t.binding.handlePopRoute();
    await _frames(t, 48);
    s.debugHereOpen = 1.0;
    s.debugMeasureContent();
    expect(s.debugHereOpen, 1.0, reason: 'measured mid-move');
    await _frames(t, 1500);
    s.debugMeasureContent();
    expect(s.debugHereOpen, isNot(1.0), reason: 'measured at rest');
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('TRIP with reduce motion (screen wiring): no rubber edge, no '
      'haptic', (t) async {
    await openTrip(t, reduce: true);
    await tripToFull(t);
    final full = _top(t, tripSheet);
    final g = await t.startGesture(Offset(195, full + 11));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -20));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_top(t, tripSheet), closeTo(full, 0.5), reason: 'no rubber');
    _haptics = 0;
    await g.up();
    await _frames(t, 600);
    expect(_haptics, 0);
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('SEARCH (Fable round 2): a body scroll at full clears '
      '"moving" at finger-up and a later animateTo gives no haptic', (t) async {
    // A short phone: the body has more than fits, so it scrolls at full.
    final c = await _openSearch(t, height: 600);
    const sk = ValueKey('finding-sheet-card');
    await _drag(t, sk, Offset(195, _top(t, sk) + 11), -440, oneToOne: false);
    await _frames(t, 1000);
    final full = _top(t, sk);
    await t.timedDragFrom(
      Offset(195, full + 200),
      const Offset(0, -96),
      const Duration(milliseconds: 800),
    );
    await _frames(t, 800);
    final s = t.state(find.byType(FindingDrivers)) as dynamic;
    final sc = t.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const ValueKey('finding-sheet-card')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(sc.position.pixels, greaterThan(10), reason: 'body scrolled');
    expect(s.debugSheetMoving, isFalse, reason: 'cleared at finger-up');
    _haptics = 0;
    await t.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
    await _frames(t, 1200);
    expect(_haptics, 0, reason: 'chevron animateTo is no user landing');
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('SEARCH with reduce motion (screen wiring): no rubber edge, no '
      'haptic', (t) async {
    final c = await _openSearch(t, reduce: true);
    const sk = ValueKey('finding-sheet-card');
    final small = _top(t, sk);
    final g = await t.startGesture(Offset(195, small + 11));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 20));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_top(t, sk), closeTo(small, 0.5), reason: 'no rubber');
    _haptics = 0;
    await g.up();
    await _frames(t, 600);
    expect(_haptics, 0);
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  // ---- Owner 2026-12-04 ("I can't swipe up/down freely, it gets stuck by
  // the cards"): the sheet follows the finger from the first pixel, keeps
  // its momentum on release, and its stops do not move under it. ----

  /// Timestamped drag (real velocity); returns finger:sheet per frame.
  Future<List<double>> track(
    WidgetTester t,
    Key sheet,
    Offset start,
    double step,
    int n,
  ) async {
    final y0 = _top(t, sheet);
    final g = await t.createGesture();
    await g.down(start, timeStamp: Duration.zero);
    final moved = <double>[];
    for (var i = 0; i < n; i++) {
      await g.moveBy(
        Offset(0, step),
        timeStamp: Duration(milliseconds: 16 * (i + 1)),
      );
      await t.pump(const Duration(milliseconds: 16));
      moved.add(_top(t, sheet) - y0);
    }
    await g.up(timeStamp: Duration(milliseconds: 16 * n + 1));
    return moved;
  }

  void expectOneToOne(List<double> moved, double step, String where) {
    // From the 2nd frame on (the 1st 10 px are inside the touch slop) the
    // sheet is exactly where the finger is: no 18 px lag.
    for (var i = 1; i < moved.length; i++) {
      expect(
        moved[i],
        closeTo(step * (i + 1), 1),
        reason:
            '$where frame ${i + 1}: finger ${step * (i + 1)}, '
            'sheet ${moved[i]}',
      );
    }
  }

  testWidgets('SEARCH 2026-12-04: 1:1 from the first pixel on the cards, '
      'header and body, both ways; stops never move under the sheet', (
    t,
  ) async {
    final c = await _openSearch(t);
    const sk = ValueKey('finding-sheet-card');
    final cards = find.byKey(const ValueKey('finding-card-stack'));
    final small = _top(t, sk);
    // The cards are below the screen at the low stop: raise to mid first
    // so the first drag really starts ON the cards.
    await _fling(t, Offset(195, small + 11), -50);
    await _frames(t, 800);
    final mid = _top(t, sk);
    for (final y in [t.getRect(cards).top + 30, mid + 45, mid + 160]) {
      expectOneToOne(await track(t, sk, Offset(195, y), -10, 12), -10, 'up@$y');
      await _frames(t, 1000);
      final top = _top(t, sk);
      expectOneToOne(
        await track(t, sk, Offset(195, top + 160), 10, 12),
        10,
        'down@${top + 160}',
      );
      await _frames(t, 1000);
    }
    // Back on the small stop, then the search copy changes for a while:
    // the small stop stays where the rider left the sheet.
    // (a fast drag on the body from full; it lands with a small bounce
    // that used to be measured as a new, 50 px higher small stop)
    await t.timedDragFrom(
      Offset(195, _top(t, sk) + 11),
      const Offset(0, -400),
      const Duration(milliseconds: 900),
    );
    await _frames(t, 1000);
    for (var k = 0; k < 3 && (_top(t, sk) - small).abs() > 1; k++) {
      await track(t, sk, Offset(195, _top(t, sk) + 160), 40, 6);
      await _frames(t, 1000);
    }
    final landed = _top(t, sk);
    expect(landed, closeTo(small, 0.5), reason: 'small stop unchanged');
    // (the copy above the cards changes as the search goes on)
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(seconds: 1));
      await _frames(t, 64);
    }
    expect(_top(t, sk), closeTo(landed, 0.5), reason: 'no snap-back later');
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('TRIP 2026-12-04: 1:1 from the first pixel on the cards and '
      'body; a release keeps its momentum to the NEXT stop (mid), not past '
      'it', (t) async {
    await openTrip(t, status: RideStatus.driverAssigned);
    final low = _top(t, tripSheet);
    final cards = find.byKey(const ValueKey('ride-sheet-card-stack'));
    expectOneToOne(
      await track(t, tripSheet, Offset(195, low + 160), -10, 12),
      -10,
      'body up',
    );
    await _frames(t, 1000);
    final mid = _top(t, tripSheet);
    expect(mid, lessThan(low - 100), reason: 'open');
    await tripToFull(t);
    final full = _top(t, tripSheet);
    final y = t.getRect(cards).top + 30;
    final moved = await track(t, tripSheet, Offset(195, y), 10, 16);
    expectOneToOne(moved, 10, 'cards down');
    // Released 160 px below full at ~625 px/s, closer to mid than to full:
    // it glides to mid, not past it to the low stop.
    await _frames(t, 1200);
    expect(_top(t, tripSheet), closeTo(mid, 0.5), reason: 'next stop = mid');
    expect(full, lessThan(mid));
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('Owner reference 2026-12-04: SEARCH stops 34.0/60.2/86.8 % of '
      'the screen, 21 pt top corners, full width; the route re-fits into the '
      'map above the sheet ~150 ms after each settle, never during a drag', (
    t,
  ) async {
    final c = await _openSearch(t);
    const sk = ValueKey('finding-sheet-card');
    const h = 844.0;
    final s = t.state(find.byType(FindingDrivers)) as dynamic;
    double height() => h - _top(t, sk);
    expect(height(), closeTo(h * 0.340, 1), reason: 'low');
    final card = t.widget<DecoratedBox>(find.byKey(sk));
    final deco = card.decoration as BoxDecoration;
    expect(
      (deco.borderRadius! as BorderRadius).topLeft,
      const Radius.circular(RiderLook.sheetRadius),
    );
    expect(t.getRect(find.byKey(sk)).width, 390, reason: 'full width');
    // A slow drag up to mid: no fit while the finger is down (even paused).
    final fits0 = s.debugRouteFits as int;
    final g = await t.createGesture();
    await g.down(Offset(195, _top(t, sk) + 11), timeStamp: Duration.zero);
    for (var i = 0; i < 22; i++) {
      await g.moveBy(
        const Offset(0, -10),
        timeStamp: Duration(milliseconds: 40 * (i + 1)),
      );
      await t.pump(const Duration(milliseconds: 40));
    }
    await _frames(t, 400);
    expect(s.debugRouteFits, fits0, reason: 'no re-fit while dragging');
    await g.up(timeStamp: const Duration(milliseconds: 1400));
    await _frames(t, 100);
    expect(height(), closeTo(h * 0.602, 1), reason: 'mid');
    expect(s.debugRouteFits, fits0, reason: 'not in the landing frame');
    await _frames(t, 300);
    expect(s.debugRouteFits, fits0 + 1, reason: 're-fit once after settle');
    expect(s.debugLastFitBottom, closeTo(h * 0.602, 1), reason: 'padding');
    // Fling up to high.
    await _fling(t, Offset(195, _top(t, sk) + 11), -50);
    await _frames(t, 800);
    expect(height(), closeTo(h * 0.868, 1), reason: 'high');
    // Owner build 52: no re-fit at the top stop (map is only a strip).
    expect(s.debugRouteFits, fits0 + 1);
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  // T20 (owner 27 Dec): on the trip the here sheet rests on its open stop
  // (515 on this screen) instead of the old trip panel's 60.2 %, and its top
  // stop is the here sheet's: 8 under the Safety Kit button (no 86.8 % cap).
  testWidgets('Owner reference 2026-12-04: TRIP open stop, top 8 under the '
      'Safety Kit button, 21 pt corners', (t) async {
    await openTrip(t);
    const h = 844.0;
    expect(h - _top(t, tripSheet), closeTo(515, 1), reason: 'open');
    final deco =
        t.widget<DecoratedBox>(find.byKey(tripSheet)).decoration
            as BoxDecoration;
    expect(
      (deco.borderRadius! as BorderRadius).topLeft,
      // Owner 2026-12-24 (rider look).
      const Radius.circular(21),
    );
    await tripToFull(t);
    final safety = t.getRect(find.byKey(const ValueKey('trip-safety-button')));
    expect(_top(t, tripSheet), closeTo(safety.bottom + 8, 1));
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('Owner build 52 (2026-12-04): when the search text changes '
      '(raise row appears, new headline), the stops and a drag in progress '
      'do not change; the sheet still goes down to the low stop', (t) async {
    final c = await _openSearch(t, priceBumpAfter: const Duration(seconds: 4));
    const sk = ValueKey('finding-sheet-card');
    const h = 844.0;
    final low = _top(t, sk);
    expect(h - low, closeTo(h * 0.340, 1));
    // A slow drag up that is still going while the search moves on.
    final g = await t.createGesture();
    await g.down(Offset(195, low + 11), timeStamp: Duration.zero);
    var ms = 0;
    for (var i = 0; i < 10; i++) {
      ms += 16;
      await g.moveBy(
        const Offset(0, -10),
        timeStamp: Duration(milliseconds: ms),
      );
      await t.pump(const Duration(milliseconds: 16));
    }
    final held = _top(t, sk);
    // The raise row and a new headline arrive while the finger holds.
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(c.showPriceBump || c.showRaiseEntry, isTrue, reason: 'text changed');
    expect(_top(t, sk), closeTo(held, 0.5), reason: 'sheet stays under finger');
    for (var i = 0; i < 4; i++) {
      ms += 16;
      await g.moveBy(
        const Offset(0, 10),
        timeStamp: Duration(milliseconds: ms),
      );
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_top(t, sk), closeTo(held + 40, 1), reason: 'drag still 1:1');
    await g.up(timeStamp: Duration(milliseconds: ms + 400));
    await _frames(t, 1000);
    // Down to the low stop: it is still 34 %, not pushed up by the text.
    await t.timedDragFrom(
      Offset(195, _top(t, sk) + 11),
      const Offset(0, 300),
      const Duration(milliseconds: 900),
    );
    await _frames(t, 1000);
    expect(h - _top(t, sk), closeTo(h * 0.340, 1), reason: 'low stop kept');
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  testWidgets('Owner build 52: route re-fit only at the low and mid stops, '
      'never at the top stop, and only once the sheet rests', (t) async {
    final c = await _openSearch(t);
    const sk = ValueKey('finding-sheet-card');
    final s = t.state(find.byType(FindingDrivers)) as dynamic;
    await _fling(t, Offset(195, _top(t, sk) + 11), -50);
    await _frames(t, 800);
    final atMid = s.debugRouteFits as int;
    await _fling(t, Offset(195, _top(t, sk) + 11), -50);
    await _frames(t, 800);
    expect(844 - _top(t, sk), closeTo(844 * 0.868, 1));
    expect(s.debugRouteFits, atMid, reason: 'no re-fit at the top stop');
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });

  for (final stop in ['mid', 'high']) {
    testWidgets('Owner build 52: released at $stop, the sheet STAYS there '
        'while the search moves on (busier -> matching longer -> still '
        'looking, raise row, timer ticks)', (t) async {
      final c = await _openSearch(
        t,
        priceBumpAfter: const Duration(seconds: 3),
      );
      const sk = ValueKey('finding-sheet-card');
      const h = 844.0;
      await _fling(t, Offset(195, _top(t, sk) + 11), -50);
      await _frames(t, 800);
      if (stop == 'high') {
        await _fling(t, Offset(195, _top(t, sk) + 11), -50);
        await _frames(t, 800);
      }
      final want = h * (stop == 'mid' ? 0.602 : 0.868);
      expect(h - _top(t, sk), closeTo(want, 1));
      final heads = <String>{};
      for (var i = 0; i < 150; i++) {
        await t.pump(const Duration(seconds: 1));
        await _frames(t, 48);
        heads.add(c.copy.headline);
        expect(
          h - _top(t, sk),
          closeTo(want, 1),
          reason: 'moved by itself at ${i + 1} s (${c.copy.headline})',
        );
      }
      expect(heads.length, greaterThan(1), reason: 'the text did change');
      // Owner correction: "I can't scroll the sheet DOWN more" - with the
      // longer text, the raise row and the "still looking" blocks, a pull
      // down still reaches the 34 % low stop (map visible) and stays.
      expect(c.showPriceBump || c.showRaiseEntry, isTrue);
      await t.timedDragFrom(
        Offset(195, _top(t, sk) + 11),
        const Offset(0, 700),
        const Duration(milliseconds: 1200),
      );
      await _frames(t, 1000);
      expect(h - _top(t, sk), closeTo(h * 0.340, 1), reason: 'low stop');
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(seconds: 1));
        await _frames(t, 48);
      }
      expect(h - _top(t, sk), closeTo(h * 0.340, 1), reason: 'stays low');
      c.dispose();
      await t.pumpWidget(const SizedBox());
      await _frames(t, 2000);
    });
  }
}
