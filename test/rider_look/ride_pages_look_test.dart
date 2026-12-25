// Driver found, Ride in progress (with the new driver card), the Safety Kit
// sheet and Ride summary in the rider look (owner approved 2026-12-24): en,
// sv and fr, large text, a 320 point phone.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../ride_selection/choose_ride_v38_harness.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

typedef Phone = (Size, double, double);

const _pickup = LatLng(59.3293, 18.0686);
const _destination = LatLng(59.3326, 18.0649);
const _driver = MatchedDriver(
  id: 'd1',
  firstName: 'Example',
  rating: 4.9,
  tripCount: 120,
  vehicleMake: 'Volvo',
  vehicleModel: 'V60',
  vehicleColor: 'White',
  plate: 'ABC 123',
);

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

Future<void> _frames(WidgetTester t, [int n = 20]) => v38Frames(t, n);

Future<void> _pump(
  WidgetTester t,
  Widget home,
  Phone phone,
  double text,
  String language,
) async {
  final (size, top, bottom) = phone;
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = FakeViewPadding(top: top, bottom: bottom)
    ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
  addTearDown(t.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await _frames(t);
}

Future<void> _ride(
  WidgetTester t,
  Phone phone,
  double text,
  String language,
  RideStatus status,
) async {
  AppScope.instance.ride.restoreFromBackend(status, id: 'trp_1');
  await RideSnapshotStore.save(
    RideSnapshot(
      status: status,
      savedAt: DateTime.now(),
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      pickupLat: _pickup.latitude,
      pickupLng: _pickup.longitude,
      destinationLat: _destination.latitude,
      destinationLng: _destination.longitude,
      rideType: 'Movera',
      price: 259,
      paymentMethod: 'Apple Pay',
      rideId: 'trp_1',
    ),
  );
  final feed = _Feed();
  await _pump(
    t,
    WaitingForDriver(
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      pickupPosition: _pickup,
      destinationPosition: _destination,
      rideType: 'Movera',
      price: 259,
      paymentMethod: 'Apple Pay',
      rideId: 'trp_1',
      driver: _driver,
      realtime: feed,
    ),
    phone,
    text,
    language,
  );
  feed.events.add(
    RideRealtimeEvent(
      rideId: 'trp_1',
      status: status,
      sequence: 1,
      version: 1,
      driver: _driver,
    ),
  );
  await _frames(t);
  if (find.byType(DriverArrivedSheet).evaluate().isNotEmpty) {
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _frames(t);
  }
}

Map<String, dynamic> _sek(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

Future<void> _leave(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(const Duration(seconds: 35));
  FindingDriverController.active = null;
  AppScope.instance.promotion.value = null;
  debugDisableShadows = true;
}

final _pages =
    <String, Future<void> Function(WidgetTester, Phone, double, String)>{
      'driver_found': (t, phone, text, l) =>
          _ride(t, phone, text, l, RideStatus.driverArriving),
      'in_trip': (t, phone, text, l) =>
          _ride(t, phone, text, l, RideStatus.tripInProgress),
      'safety_kit': (t, phone, text, l) async {
        await _pump(
          t,
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    unawaited(showRideSafetyKit(context, rideId: 'trp_1')),
                child: const Text('open', textScaler: TextScaler.noScaling),
              ),
            ),
          ),
          phone,
          text,
          l,
        );
        await t.tap(find.text('open'));
        await _frames(t);
      },
      'summary': (t, phone, text, l) => _pump(
        t,
        RideCompleted(
          rideId: 'trp_1',
          persistOnDemandState: false,
          feedbackAvailableOnCompletion: true,
          showConnectionBanner: false,
          receiptLoader: (_) async => ServerReceipt.tryParse({
            'tripId': 'trp_1',
            'total': _sek(25900),
            'paymentMethod': 'card',
            'walletPaid': _sek(0),
            'cashPaid': _sek(0),
            'receiptNumber': 'SE-2026-000123',
          }),
        ),
        phone,
        text,
        l,
      ),
    };

const Phone _iphone = (Size(402, 874), 59, 34);

void main() {
  setUpAll(loadRealFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A drawn map: no plugin is asked.
    CustomGoogleMap.debugWaitForMaps = false;
    final old = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = DrawingMaps();
    addTearDown(() {
      CustomGoogleMap.debugWaitForMaps = null;
      GoogleMapsFlutterPlatform.instance = old;
    });
  });

  Future<void> shot(WidgetTester t, String name) async {
    for (final el in find.byType(Image).evaluate()) {
      await t.runAsync(() => precacheImage((el.widget as Image).image, el));
    }
    await precacheDrawings(t);
    await _frames(t, 4);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
    expect(t.takeException(), isNull);
  }

  for (final MapEntry(key: page, value: open) in _pages.entries) {
    for (final (name, lang, phone, text) in const [
      ('en', 'en', _iphone, 1.0),
      ('sv', 'sv', _iphone, 1.0),
      ('fr', 'fr', _iphone, 1.0),
      ('large_text', 'en', _iphone, 1.6),
      ('320', 'fr', (Size(320, 568), 20.0, 0.0), 1.0),
    ]) {
      testWidgets('$page, $name', (t) async {
        debugDisableShadows = false;
        await open(t, phone, text, lang);
        await shot(t, '${page}_$name');
        await _leave(t);
      });
    }
  }

  testWidgets('the summary further down, five stars given', (t) async {
    debugDisableShadows = false;
    await _pages['summary']!(t, _iphone, 1, 'en');
    await t.tap(find.byKey(const ValueKey('rating-star-5')));
    await _frames(t, 4);
    await t.drag(find.text('Trip complete'), const Offset(0, -420));
    await _frames(t);
    await shot(t, 'summary_rated');
    await _leave(t);
  });

  for (final page in ['driver_found', 'in_trip']) {
    testWidgets('$page: the driver card keeps its outer size, 48 to tap, and '
        'no blue at the top of the map page', (t) async {
      await _pages[page]!(t, _iphone, 1, 'en');
      expect(t.takeException(), isNull);
      // Owner 2026-12-25 (SPEC-DRIVER-HERE.md): until the pickup the driver
      // card, the head and the Share button are those of the new sheet.
      final here = page == 'driver_found';
      final card = t.getSize(find.byKey(const ValueKey('driver-on-way-card')));
      expect(card.width, here ? 370 : 362);
      expect(card.height, closeTo(here ? 82 : 185, 1));
      for (final key in ['waiting-call', 'waiting-chat', 'waiting-more']) {
        final size = t.getSize(find.byKey(ValueKey(key)));
        expect(size.height, greaterThanOrEqualTo(48), reason: key);
        expect(size.width, greaterThanOrEqualTo(48), reason: key);
      }
      final at = await paintedPixels(t);
      for (final y in [0.0, 20.0, 58.0]) {
        expect(
          at(3, y),
          isNot(isPaint(topBlueAt(y, 59), within: 6)),
          reason: '$y',
        );
      }
      final sheet = t.getRect(find.byKey(const ValueKey('waiting-sheet-card')));
      expect(
        at(40, sheet.top + 1),
        isPaint(here ? Colors.white : sheetTopBlueAt(1)),
      );
      // Clean: the share button and the empty track are grey.
      final share = t.getRect(find.byType(WaitingShareButton));
      expect(
        at(share.left + 6, share.center.dy),
        isPaint(here ? HereLook.button : RiderLook.card),
      );
      final line = t.getRect(
        here
            ? find.byType(HereProgress)
            : find.byKey(const ValueKey('search-progress-line')),
      );
      expect(
        at(line.right - 6, line.center.dy),
        isPaint(const Color(0xFFE6E8EC)),
      );
      await _leave(t);
    });
  }

  for (final top in [59.0, 0.0]) {
    testWidgets('Ride summary: blue behind the clock to the very edge, '
        'inset $top', (t) async {
      await _pages['summary']!(t, (const Size(402, 874), top, 0), 1, 'en');
      for (var turn = 0; turn < 2; turn++) {
        final at = await paintedPixels(t);
        for (final y in [0.0, 20.0, 50.0, top + 60]) {
          expect(
            at(3, y),
            isPaint(topBlueAt(y, top)),
            reason: 'y $y, turn $turn',
          );
        }
        await t.drag(find.text('Trip complete'), const Offset(0, -60));
        await t.pump();
      }
      await _leave(t);
    });
  }
}
