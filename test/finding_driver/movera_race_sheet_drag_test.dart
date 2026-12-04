import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/movera_race.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

class _Location extends SearchingRiderLocation {
  _Location(this.fix);
  GeoPoint? fix;
  GeoPoint? afterRequest;
  int requests = 0;
  @override
  Future<GeoPoint?> current() async => fix;
  @override
  Future<GeoPoint?> request() async {
    requests++;
    fix = afterRequest;
    return fix;
  }
}

const _pickup = LatLng(59.1955, 17.6165);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previous;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    previous = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });

  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  Future<void> settle(WidgetTester tester, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpFinding(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ApiClient(client: InProcessMockClient());
    final realtime = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, __) => MaterialApp(
            navigatorKey: nav,
            home: const Scaffold(body: Text('home')),
          ),
        ),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.findingDriver),
        builder: (_) => FindingDrivers(
          pickupAddress: 'Klockarvägen, Bårsta',
          destinationAddress: 'Södertälje centrum',
          pickupPosition: _pickup,
          destinationPosition: const LatLng(59.2000, 17.6300),
          rideType: 'Movera',
          price: 149,
          paymentMethod: 'Cash',
          realtime: realtime,
          controller: controller,
          riderLocation: _Location(null),
        ),
      ),
    );
    await settle(tester);
  }

  SearchingCardStackState stack(WidgetTester tester) => tester
      .state<SearchingCardStackState>(find.byType(SearchingCardStack).first);

  /// The game drew over a found card in the last frame (the overlay's own
  /// paint probe: it paints only when it found the front game card).
  bool painted() => MoveraRaceInCard.debugLastPaintFoundCard;

  testWidgets(
    'real FindingDrivers: the open game stays painted on EVERY frame while '
    'the sheet is dragged 30 / 64 / 200 px, flung and dragged up; it steers '
    'right after',
    (tester) async {
      await pumpFinding(tester);
      final cards = find.byKey(const ValueKey('finding-card-stack'));
      // Raise the sheet (drag its top edge up) until the cards are on
      // screen.
      final sheet = find.byKey(const ValueKey('finding-sheet-card'));
      for (var i = 0; i < 4 && tester.getRect(cards).top + 360 > 830; i++) {
        await tester.dragFrom(
          tester.getTopLeft(sheet) + const Offset(195, 20),
          const Offset(0, -500),
        );
        await settle(tester, 10);
      }
      // Owner sheet reference 2026-12-04: the top stop is 86.8 % of the
      // screen, so the last part of the card is reached by scrolling the
      // sheet body (as a rider does).
      for (var i = 0; i < 4 && tester.getRect(cards).top + 360 > 830; i++) {
        await tester.dragFrom(
          tester.getTopLeft(sheet) + const Offset(195, 120),
          const Offset(0, -60),
        );
        await settle(tester, 10);
      }
      expect(tester.getRect(cards).top + 360, lessThan(844));
      final ids = SearchingSheetSettings.current.shown
          .map((c) => c.id)
          .toList();
      while (ids[stack(tester).index] != 'game') {
        stack(tester).go(1);
        await settle(tester, 8);
      }
      await tester.tap(
        find.byKey(const ValueKey('searching-card-button-game')).hitTestable(),
      );
      await settle(tester, 5);
      expect(find.byType(MoveraRace), findsOneWidget);
      expect(painted(), isTrue);

      Future<void> dragFrames(Offset by, {int steps = 10}) async {
        final r = tester.getRect(find.byType(MoveraRace));
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.top, lessThan(800));
        final g = await tester.startGesture(r.topCenter + const Offset(0, 40));
        for (var i = 0; i < steps; i++) {
          await g.moveBy(by / steps.toDouble());
          await tester.pump(const Duration(milliseconds: 16));
          expect(painted(), isTrue, reason: 'drag $by step $i');
        }
        await g.up();
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(painted(), isTrue, reason: 'settle after $by frame $i');
        }
      }

      for (final dy in [30.0, 64.0, 200.0]) {
        await dragFrames(Offset(0, dy));
        await dragFrames(Offset(0, -dy));
      }
      // A fling down and back up.
      await tester.fling(find.byType(MoveraRace), const Offset(0, 160), 1500);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(painted(), isTrue, reason: 'fling frame $i');
      }
      await settle(tester, 5);
      // Back up (the fling may have lowered the sheet).
      for (
        var i = 0;
        i < 4 && tester.getRect(find.byType(MoveraRace)).bottom > 820;
        i++
      ) {
        await tester.dragFrom(
          tester.getTopLeft(sheet) + const Offset(195, 20),
          const Offset(0, -500),
        );
        await settle(tester, 10);
      }
      expect(painted(), isTrue);

      // It still takes touches: start and steer right away.
      await tester.tap(find.byKey(const ValueKey('race-start')));
      await tester.pump(const Duration(milliseconds: 16));
      final race = tester
          .widget<MoveraRace>(find.byType(MoveraRace))
          .controller;
      race.engine.holdSpawns();
      final lane = race.engine.lane;
      await tester.timedDragFrom(
        tester.getRect(find.byType(MoveraRace)).topCenter + const Offset(0, 60),
        const Offset(90, 0),
        const Duration(milliseconds: 120),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(race.engine.lane, (lane + 1).clamp(0, 2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('plain scroll view host: painted on every scroll frame and '
      'after it settles', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 300),
                KeyedSubtree(
                  key: key,
                  child: MoveraRaceInCard(
                    race: race,
                    stackKey: key,
                    stack: SearchingCardStack(
                      cards: SearchingSheetSettings.current.shown,
                      lang: 'sv',
                      autoAdvanceSeconds: 0,
                      swipeBlocked: race.capturing,
                      onAction: (_) {},
                    ),
                  ),
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );
    final ids = SearchingSheetSettings.current.shown.map((c) => c.id).toList();
    while (ids[stack(tester).index] != 'game') {
      stack(tester).go(1);
      await tester.pumpAndSettle();
    }
    race.openGame(frontIsGame: moveraRaceFrontIsGame(key, ids));
    await tester.pumpAndSettle();
    expect(painted(), isTrue);
    final g = await tester.startGesture(const Offset(200, 500));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
      expect(painted(), isTrue, reason: 'scroll frame $i');
    }
    await g.up();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(painted(), isTrue, reason: 'settle frame $i');
    }
    await tester.pumpAndSettle();
    expect(painted(), isTrue);
    expect(tester.takeException(), isNull);
  });
}
