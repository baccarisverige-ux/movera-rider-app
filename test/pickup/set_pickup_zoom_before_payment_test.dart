// Owner 2026-12-21 and 2026-12-23 ("Zoom out more before showing the Apple
// Pay or Google Pay or whatever"; "if there is no payment screen, you just
// like usual"): on the real page, from every state of the new screen.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/real_fonts.dart';

Finder _key(String name) => find.byKey(ValueKey('set-pickup-$name'));

/// An airport with one terminal, Set pickup's point on it.
Map<String, dynamic> _airport() => {
  'items': [
    {
      'airportId': 'arn',
      'code': 'ARN',
      'name': 'Stockholm Arlanda',
      'city': 'Stockholm',
      'center': {'lat': pickupHome.latitude, 'lng': pickupHome.longitude},
      'radiusMeters': 3000,
      'points': [
        {
          'pointId': 't5',
          'label': 'Terminal 5',
          'lat': pickupHome.latitude,
          'lng': pickupHome.longitude,
        },
      ],
    },
  ],
};

void main() {
  setUpAll(loadRealFonts);
  late GeolocatorPlatform phone;
  late GoogleMapsFlutterPlatform before;
  late DrawingMaps maps;
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues({});
    AirportPlaceMemory.clear();
    phone = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = HereGeolocator(
      metresFrom(pickupHome, north: -150, east: 90),
    );
    before = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = maps = DrawingMaps();
    CustomGoogleMap.debugWaitForMaps = false;
  });
  tearDown(() {
    GeolocatorPlatform.instance = phone;
    GoogleMapsFlutterPlatform.instance = before;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  Future<SpotStand> confirmed(WidgetTester tester, {bool used = false}) async {
    final stand = SpotStand(tester)..maps = maps;
    await stand.open(
      used: used ? [usedAt(pickupHome)] : const [],
      walk: FakeWalk(),
      hold: true,
    );
    expect(_key('used-card'), used ? findsOneWidget : findsNothing);
    await stand.settle(12);
    expect(maps.camera!.zoom, greaterThan(16.3), reason: 'closer by then');
    expect(_key('label'), findsOneWidget);
    await tester.tap(_key('confirm'));
    await stand.settle(2);
    expect(stand.result!.hold, isNotNull);
    return stand;
  }

  for (final used in [true, false]) {
    testWidgets('${used ? 'a place used before' : 'a new place'}: first the '
        'zoom, one level wider than before and on the pickup, then the '
        'payment screen', (tester) async {
      final stand = await confirmed(tester, used: used);
      final pin = tester.getRect(_key('pin'));
      final opened = maps.camera!;
      final box = tester.getRect(find.byType(CustomGoogleMap));
      final tip = pin.top + pickupPinTipOffset;
      maps.cameraUpdates.clear();
      final log = <String>[];
      unawaited(
        stand.result!.hold!.startSearching().then((_) => log.add('sheet')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final update = maps.cameraUpdates.single.update;
      expect(log, isEmpty, reason: 'the map still moves');
      // Before today: two levels from where it opened.
      expect(update, isA<CameraUpdateNewLatLngZoom>());
      final to = update as CameraUpdateNewLatLngZoom;
      expect(to.zoom, lessThanOrEqualTo(opened.zoom - 2 - 1));
      // The pickup stays exactly where its pin stood.
      final ground = setPickupPointAbove(
        to.latLng,
        to.zoom,
        box.center.dy - tip,
      );
      expect(ground.latitude, closeTo(pickupHome.latitude, 5e-6));
      expect(ground.longitude, closeTo(pickupHome.longitude, 1e-9));
      // Nothing of the old place hangs over the moving map.
      expect(_key('label'), findsNothing);
      expect(_key('layers'), findsNothing);
      expect(
        tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap)).polylines,
        isEmpty,
      );
      await tester.pump(D15Timing.searchZoom);
      await tester.pump();
      expect(log, ['sheet']);
      expect(
        D15Timing.searchZoom,
        lessThanOrEqualTo(const Duration(milliseconds: 650)),
      );
      await stand.close();
    });
  }

  testWidgets('no payment screen: nothing waits for the zoom', (tester) async {
    final stand = await confirmed(tester, used: true);
    var held = false;
    unawaited(
      stand.result!.hold!
          .startSearching(waitForZoom: false)
          .then((_) => held = true),
    );
    await tester.pump();
    await tester.pump();
    expect(held, isTrue);
    await stand.close();
  });

  testWidgets('pay in car: no zoom at all', (tester) async {
    final stand = await confirmed(tester);
    maps.cameraUpdates.clear();
    await stand.settle();
    expect(maps.cameraUpdates, isEmpty);
    await stand.close();
  });

  testWidgets('at an airport: the old look, and the same zoom', (tester) async {
    final stand = SpotStand(tester)
      ..maps = maps
      ..newPrice = (_) => const SetPickupFare(totalKr: 231, quoteId: 'q2');
    await stand.open(
      hold: true,
      airports: AirportRepository(
        get: (path) async => path == AirportRepository.path
            ? _airport()
            : (_airport()['items'] as List).first as Map<String, dynamic>,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await stand.settle(20);
    expect(_key('ride-picture'), findsOneWidget);
    expect(find.byIcon(Icons.layers_outlined), findsOneWidget);
    expect(_key('back'), findsNothing);
    expect(_key('label'), findsNothing);
    await tester.tap(_key('confirm'));
    await stand.settle(2);
    maps.cameraUpdates.clear();
    var sheet = false;
    unawaited(stand.result!.hold!.startSearching().then((_) => sheet = true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(sheet, isFalse);
    expect(
      (maps.cameraUpdates.single.update as CameraUpdateNewLatLngZoom).zoom,
      lessThanOrEqualTo(13.2),
    );
    await stand.settle(8);
    expect(sheet, isTrue);
    await stand.close();
  });

  testWidgets('an airport found late: seen from the height it always was', (
    tester,
  ) async {
    final answer = Completer<void>();
    final stand = SpotStand(tester)..maps = maps;
    await stand.open(
      airports: AirportRepository(
        get: (path) async {
          await answer.future;
          return path == AirportRepository.path
              ? _airport()
              : (_airport()['items'] as List).first as Map<String, dynamic>;
        },
      ),
    );
    await stand.settle(12);
    expect(maps.camera!.zoom, closeTo(17.7, .001));
    answer.complete();
    await stand.settle();
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await stand.settle(20);
    expect(maps.camera!.zoom, 16.2);
    expect(find.byIcon(Icons.layers_outlined), findsOneWidget);
    await stand.close();
  });

  testWidgets('an airport pickup looks to the last pixel as before the new '
      'look', (tester) async {
    final pictures = <List<int>>[];
    for (final look in [false, true]) {
      SetPickupPage.spotLook = look;
      addTearDown(() => SetPickupPage.spotLook = true);
      AirportPlaceMemory.clear();
      final stand = SpotStand(tester)
        ..maps = maps
        ..newPrice = (_) => const SetPickupFare(totalKr: 231, quoteId: 'q2');
      await stand.open(
        airports: AirportRepository(
          get: (path) async => path == AirportRepository.path
              ? _airport()
              : (_airport()['items'] as List).first as Map<String, dynamic>,
        ),
        payment: const SetPickupPayment(brand: 'card', name: 'V', detail: ''),
      );
      await tester.tap(find.byKey(const ValueKey('airport-confirm')));
      await stand.settle(60);
      // The car's picture is read for real: wait for it.
      await precacheShownImages(tester);
      await stand.settle(3);
      expect(maps.camera!.zoom, 16.2);
      for (final open in [false, true]) {
        if (open) {
          await tester.tap(_key('handle'));
          await stand.settle(8);
        }
        final image = await captureImage(
          tester.element(find.byType(SetPickupPage)),
        );
        final bytes = await tester.runAsync(image.toByteData);
        pictures.add(bytes!.buffer.asUint8List());
        image.dispose();
      }
      await stand.close();
    }
    expect(pictures[2], pictures[0], reason: 'closed');
    expect(pictures[3], pictures[1], reason: 'pulled up');
    expect(pictures[0], isNot(pictures[1]));
  });
}
