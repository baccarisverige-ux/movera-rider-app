// "Checking for nearby drivers" with its four cards in the rider look (owner
// approved 2026-12-24). The sheet's stops and movement, what the buttons do
// and the cards' order are checked where they always were
// (test/finding_driver, test/sheet_drag).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

class _Realtime extends RideRealtime {
  final c = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => c.stream;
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
  void dispose() => c.close();
}

const _sheet = ValueKey('finding-sheet-card');
const _shot = ValueKey('search-look');
var _rides = 0;

void main() {
  late InProcessMockClient server;
  late _Realtime realtime;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    FindingDriverController.active = null;
    server = InProcessMockClient();
    realtime = _Realtime();
    _rides++;
  });

  Future<void> open(
    WidgetTester t, {
    String language = 'en',
    Size size = const Size(402, 874),
    double text = 1,
    Duration late = const Duration(minutes: 5),
  }) async {
    debugDisableShadows = false;
    final tall = size.height > 600;
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = FakeViewPadding(top: tall ? 59 : 20, bottom: tall ? 34 : 0)
      ..viewPadding = FakeViewPadding(
        top: tall ? 59 : 20,
        bottom: tall ? 34 : 0,
      );
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    L10n.use(language);
    addTearDown(() => L10n.use('en'));
    AppScope.instance.realtime.markConnected();
    final id = 'look$_rides';
    server.rides[id] = {'id': id, 'status': 'findingDriver'};
    AppScope.instance.ride
      ..rideId = id
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..bookedPaymentMethodId = 'cash';
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      RepaintBoundary(
        key: _shot,
        child: ScreenUtilInit(
          designSize: const Size(375, 812),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            navigatorKey: nav,
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      ),
    );
    nav.currentState!.push(
      RideStageTransition(
        FindingDrivers(
          pickupAddress: 'Street 1, City',
          destinationAddress: 'Street 2, City',
          pickupPosition: const LatLng(59.1962, 17.6279),
          destinationPosition: const LatLng(59.33, 18.0587),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Pay in car',
          realtime: realtime,
          searchStartedAt: DateTime.now(),
          controller: FindingDriverController(
            realtime: realtime,
            api: ApiClient(client: server),
            searchTimeout: late,
          ),
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      ),
    );
    await t.pump();
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await precacheDrawings(t);
    // The shield of the Safety Kit button, also in the first picture.
    await t.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/safety_kit_shield.png'),
        t.element(find.byKey(_shot)),
      ),
    );
    await t.pump();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    FindingDriverController.active = null;
    debugDisableShadows = true;
  }

  Future<void> pull(WidgetTester t, double by) async {
    final top = t.getRect(find.byKey(_sheet)).top;
    await t.timedDragFrom(
      Offset(t.view.physicalSize.width / 2, top + 11),
      Offset(0, -by),
      const Duration(milliseconds: 500),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    expect(t.takeException(), isNull);
    await expectLater(
      find.byKey(_shot),
      matchesGoldenFile('goldens/search_$name.png'),
    );
  }

  for (final (name, language, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('large_text', 'en', Size(402, 874), 1.6),
    ('320', 'fr', Size(320, 568), 1.0),
  ]) {
    testWidgets('Checking for nearby drivers, $name', (t) async {
      await open(t, language: language, size: size, text: text);
      await shot(t, '${name}_open');
      await pull(t, size.height * .6);
      await shot(t, '${name}_up');
      await close(t);
    });
  }

  testWidgets('the late search and the open money row', (t) async {
    await open(t, late: const Duration(seconds: 1));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await pull(t, 500);
    await t.tap(find.byKey(const ValueKey('raise-bid-toggle')));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await shot(t, 'late_money');
    await close(t);
  });

  for (final language in ['en', 'sv', 'fr']) {
    testWidgets('the four cards, $language', (t) async {
      await open(t, language: language);
      await pull(t, 500);
      final stack = t.state<SearchingCardStackState>(
        find.byType(SearchingCardStack),
      );
      for (final (i, id) in ['safety', 'payment', 'places', 'game'].indexed) {
        expect(stack.index, i);
        final card = find.byKey(ValueKey('searching-card-$id'));
        final drawing = t.widget<SvgPicture>(
          find.descendant(of: card, matching: find.byType(SvgPicture)),
        );
        expect(
          (drawing.bytesLoader as SvgAssetLoader).assetName,
          [
            RiderPicture.yourSafety,
            RiderPicture.payInTheCar,
            RiderPicture.saveYourPlaces,
            RiderPicture.moveraRace,
          ][i].asset,
        );
        await shot(t, 'card_${id}_$language');
        await t.timedDragFrom(
          t.getCenter(card),
          const Offset(-220, 0),
          const Duration(milliseconds: 200),
        );
        for (var k = 0; k < 20; k++) {
          await t.pump(const Duration(milliseconds: 50));
        }
      }
      await close(t);
    });
  }

  testWidgets('light blue from the sheet top, also while its content scrolls', (
    t,
  ) async {
    await open(t);
    Future<void> look(String when) async {
      final top = t.getRect(find.byKey(_sheet)).top;
      final at = await paintedPixels(t);
      for (final dy in [2.0, 11.0, 20.0]) {
        final y = (top + dy).ceilToDouble();
        expect(at(60, y), isPaint(sheetTopBlueAt(y - top)), reason: when);
      }
    }

    await look('open');
    await pull(t, 500);
    await look('up');
    await t.drag(
      find.byKey(const ValueKey('finding-panel-body')),
      const Offset(0, -60),
    );
    await t.pump(const Duration(milliseconds: 300));
    await look('scrolled');
    await close(t);
  });
}
