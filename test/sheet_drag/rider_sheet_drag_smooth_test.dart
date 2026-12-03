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
    t.view.physicalSize = const Size(390, 844);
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
      priceBumpAfter: const Duration(hours: 1),
    );
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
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
    expect(
      t.getRect(stack).top,
      lessThan(screenH - 40),
      reason: 'small stop shows the top of the cards',
    );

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

  testWidgets('TRIP sheet: no screen rebuilds while dragging, quick settle, '
      'rubber edge, map reframes once after the final settle', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.driverAssigned,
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

    // Drag down to the low stop: 1:1, no screen rebuild, the map's camera
    // room does not change mid-drag (or during the settle).
    final g = await t.startGesture(Offset(195, mid + 11));
    await t.pump(const Duration(milliseconds: 16));
    _rebuilt.clear();
    for (var i = 1; i <= 12; i++) {
      await g.moveBy(const Offset(0, 25));
      await t.pump(const Duration(milliseconds: 16));
      if (i > 1) {
        expect((_top(t, sk) - mid - 25 * i).abs(), lessThan(26));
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
    expect(ms, lessThan(350), reason: 'settle took $ms ms');
    await _frames(t, 300);
    expect(clearance(), isNot(clear0), reason: 'map reframes after settle');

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
  });

  testWidgets('TRIP: a drag that ends without moving the sheet does not '
      'leave it "moving" (back still lowers it and the map reframes)', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.driverAssigned,
      id: 'probe2',
    );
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
          driver: const MatchedDriver(id: 'a', firstName: 'Anna'),
          realtime: _Feed(),
        ),
      ),
    );
    await _frames(t, 1500);
    const sk = ValueKey<String>('waiting-sheet-card');
    final map = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_WaitingRideMap',
    );
    double clearance() => (t.widget(map) as dynamic).cameraBottomPadding;
    // Up to full by a user drag (lands, map reframes).
    await t.timedDragFrom(
      Offset(195, _top(t, sk) + 11),
      const Offset(0, -300),
      const Duration(milliseconds: 600),
    );
    await _frames(t, 1000);
    final atFull = clearance();
    // A drag that starts and is cancelled before the sheet moves.
    final g = await t.startGesture(Offset(195, _top(t, sk) + 11));
    await g.moveBy(const Offset(0, 30));
    await t.pump(const Duration(milliseconds: 16));
    await g.moveBy(const Offset(0, -30));
    await t.pump(const Duration(milliseconds: 16));
    await g.cancel();
    await _frames(t, 600);
    // Back (before pickup) lowers the sheet programmatically: the map
    // reframes once it rests.
    await t.binding.handlePopRoute();
    await _frames(t, 1500);
    expect(clearance(), isNot(atFull), reason: 'settle still runs');
    await t.pumpWidget(const SizedBox());
    await _frames(t, 2000);
  });
}
