// Owner 2026-12-23 (decisions 159 to 181; pictures
// set-pickup-approved-3-2026-12-23.png and set-pickup-same-shape-4): Set
// pickup for every place that is not an airport.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_walk.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/real_fonts.dart';

Finder _key(String name) => find.byKey(ValueKey('set-pickup-$name'));

void main() {
  setUpAll(loadRealFonts);
  late GeolocatorPlatform before;
  late HereGeolocator phone;
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues({});
    before = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = phone = HereGeolocator(pickupHome);
  });
  tearDown(() => GeolocatorPlatform.instance = before);

  FilledButton confirm(WidgetTester t) =>
      t.widget<FilledButton>(_key('confirm'));

  final far = metresFrom(pickupHome, north: -150, east: 90);

  group('state 1, a place used before', () {
    testWidgets('title, address, search, the card, choose on the map; no car, '
        'no bar, nothing at the top right', (tester) async {
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)]);
      final sheet = tester.getRect(_key('sheet'));
      expect(sheet, const Rect.fromLTRB(0, 547, 402, 874));
      expect(find.text('Confirm pickup spot'), findsOneWidget);
      expect(tester.widget<Text>(_key('line')).data, 'Klockarvägen 37');
      final card = tester.getRect(_key('used-card'));
      // The Container's rect counts its margin.
      expect(card.left, 0);
      expect(card.top, sheet.top + 72);
      expect(find.text('Klockarvägen'), findsOneWidget);
      final badge = tester.getRect(find.text('Previously used'));
      expect(badge.right, 402 - 16 - 3 - 10 - 7);
      expect(find.text('Choose on the map'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
      expect(
        tester.getRect(_key('confirm')),
        const Rect.fromLTRB(16, 783, 386, 839),
      );
      expect(_key('ride-picture'), findsNothing);
      expect(find.byIcon(Icons.layers_outlined), findsNothing);
      expect(find.byTooltip('Back'), findsNothing, reason: 'the old bar');
      expect(tester.getRect(_key('back')), const Rect.fromLTWH(16, 62, 48, 48));
      await stand.close();
    });

    testWidgets('same street and number some metres away counts, another '
        'number or a far place does not', (tester) async {
      final spots = PickupSpotsController(
        store: MemoryPickups([usedAt(pickupHome)]),
      );
      Future<bool> used(double north, String address) => spots.usedBefore(
        at: metresFrom(pickupHome, north: north),
        address: address,
      );
      expect(await used(5, 'Current location'), isTrue);
      expect(await used(90, 'Klockarvägen 37, Södertälje'), isTrue);
      expect(await used(90, 'Klockarvägen 47, Södertälje'), isFalse);
      expect(await used(90, ''), isFalse);
      expect(await used(400, 'Klockarvägen 37, Södertälje'), isFalse);
    });

    testWidgets('"Choose on the map" leads to state 2', (tester) async {
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)]);
      await tester.tap(_key('choose-on-map'));
      await stand.settle(3);
      expect(find.text('Drag map to move pin'), findsOneWidget);
      expect(find.text('Near Klockarvägen 37'), findsOneWidget);
      expect(_key('used-card'), findsNothing);
      expect(stand.repriced, isEmpty);
      await stand.close();
    });
  });

  group('state 2, a new place', () {
    testWidgets('sizes and words of the picture', (tester) async {
      final stand = SpotStand(tester);
      await stand.open();
      final sheet = tester.getRect(_key('sheet'));
      expect(sheet, const Rect.fromLTRB(0, 617, 402, 874));
      expect(find.text('Drag map to move pin'), findsOneWidget);
      expect(find.text('Near Klockarvägen 37'), findsOneWidget);
      expect(find.text('Södertälje'), findsOneWidget);
      expect(
        tester.getRect(_key('address-row')),
        const Rect.fromLTRB(16, 701, 386, 763),
      );
      expect(
        tester.getRect(_key('confirm')),
        const Rect.fromLTRB(24, 783, 378, 839),
      );
      expect(_key('moving-line'), findsNothing);
      await stand.close();
    });

    testWidgets('a place searched and used before shows state 1 again', (
      tester,
    ) async {
      final there = metresFrom(pickupHome, north: 900);
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(there, 'Storgatan 2, Södertälje')]);
      stand.geocoder.found = PlaceResult(
        point: GeoPoint(there.latitude, there.longitude),
        address: 'Storgatan 2, Södertälje',
      );
      await tester.tap(_key('address-row'));
      await stand.settle(6);
      await tester.enterText(find.byType(TextField), 'Storgatan 2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await stand.settle();
      expect(_key('used-card'), findsOneWidget);
      expect(tester.widget<Text>(_key('line')).data, 'Storgatan 2');
      expect(find.text('Storgatan'), findsOneWidget);
      expect(stand.repriced, hasLength(1));
      await stand.close();
    });

    testWidgets('no street: said plainly, no label over the pin', (
      tester,
    ) async {
      final stand = SpotStand(tester);
      await stand.open();
      stand.geocoder.street = null;
      await stand.startDrag(north: 500);
      await stand.endDrag();
      expect(find.textContaining('Near'), findsNothing);
      expect(find.textContaining('Dropped pin'), findsOneWidget);
      expect(_key('label'), findsNothing);
      await stand.close();
    });

    testWidgets('no position: the button waits until the pin is set', (
      tester,
    ) async {
      final stand = SpotStand(tester);
      await stand.open(fallback: true, address: 'Location off, set pickup');
      expect(confirm(tester).onPressed, isNull);
      await stand.startDrag(north: 60);
      await stand.endDrag();
      expect(confirm(tester).onPressed, isNotNull);
      await stand.close();
    });
  });

  group('state 3, the map moves', () {
    testWidgets('blue line, grey button without an answer, no label; then all '
        'back', (tester) async {
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)]);
      stand.newPrice = (_) =>
          const SetPickupFare(totalKr: 245, quoteId: 'q2', lockMeters: 300);
      expect(_key('label'), findsOneWidget);
      await stand.startDrag(north: 400);
      expect(_key('moving-line'), findsOneWidget);
      expect(find.text('Drag map to move pin'), findsOneWidget);
      expect(confirm(tester).onPressed, isNull);
      expect(_key('label'), findsNothing);
      await tester.tap(_key('confirm'), warnIfMissed: false);
      await tester.pump();
      await stand.endDrag();
      expect(stand.closed, isFalse, reason: 'the grey button did nothing');
      expect(_key('moving-line'), findsNothing);
      expect(confirm(tester).onPressed, isNotNull);
      expect(find.text('Near Klockarvägen 47'), findsOneWidget);
      expect(find.text('Pickup at Klockarvägen 47'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
      expect(find.text(' · 245,00 kr'), findsOneWidget);
      await stand.settle(45);
      expect(find.text('Confirm'), findsOneWidget);
      expect(find.text(' · 245,00 kr'), findsNothing);
      await stand.close();
    });

    testWidgets('at rest one tap is enough, also while the new price is on '
        'its way: booked at that price', (tester) async {
      final stand = SpotStand(tester);
      await stand.open();
      stand.geocoder.wait = Completer<void>();
      stand.newPrice = (_) =>
          const SetPickupFare(totalKr: 245, quoteId: 'q2', lockMeters: 300);
      await stand.startDrag(north: 400);
      stand.map.onCameraIdle!();
      await tester.pump();
      await tester.tap(_key('confirm'));
      await stand.settle(2);
      expect(stand.closed, isFalse);
      stand.geocoder.wait!.complete();
      await stand.settle();
      expect(stand.result!.fareQuoteId, 'q2');
      expect(stand.result!.address, contains('Klockarvägen 47'));
      await stand.close();
    });

    testWidgets('inside the circle: no new price, no address call', (
      tester,
    ) async {
      final stand = SpotStand(tester);
      await stand.open();
      await stand.startDrag(north: 100);
      await stand.endDrag();
      expect(stand.repriced, isEmpty);
      expect(stand.geocoder.reverseCalls, 0);
      expect(find.text('Confirm'), findsOneWidget);
      await stand.close();
    });

    testWidgets("a phone map's first reports are not a move", (tester) async {
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)]);
      await stand.startDrag(north: .4);
      expect(_key('used-card'), findsOneWidget);
      expect(_key('moving-line'), findsNothing);
      await stand.endDrag();
      expect(_key('used-card'), findsOneWidget);
      await stand.close();
    });
  });

  group('the way to walk', () {
    testWidgets('without the call: no line, no minutes, no hole', (
      tester,
    ) async {
      phone.at = far;
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)]);
      expect(_key('walk-minutes'), findsNothing);
      expect(stand.map.polylines, isEmpty);
      expect(find.textContaining('min'), findsNothing);
      await stand.close();
    });

    testWidgets('an answer: the line in dashes and its minutes', (
      tester,
    ) async {
      phone.at = far;
      final walk = FakeWalk();
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)], walk: walk);
      expect(walk.asked, [(from: far, to: pickupHome)]);
      expect(find.text('2 min'), findsOneWidget);
      expect(
        tester.getRect(_key('sheet')),
        const Rect.fromLTRB(0, 534, 402, 874),
      );
      final lines = stand.map.polylines!;
      expect(lines.length, greaterThan(5));
      final white = lines.firstWhere((l) => l.color == Colors.white);
      expect(white.points.first, far);
      expect(white.points.last, pickupHome);
      for (final dash in lines.where((l) => l != white)) {
        expect(dash.color, const Color(0xFF28704A));
      }
      await stand.close();
    });

    testWidgets('opens close; with a way to walk as close as all of it fits '
        'above the sheet, never wider than before', (tester) async {
      CustomGoogleMap.debugWaitForMaps = false;
      final old = GoogleMapsFlutterPlatform.instance;
      addTearDown(() {
        CustomGoogleMap.debugWaitForMaps = null;
        GoogleMapsFlutterPlatform.instance = old;
      });
      for (final (metres, zoomed) in [
        (null, 17.7),
        (50.0, 17.7),
        (120.0, null),
        (900.0, 16.2),
      ]) {
        final maps = DrawingMaps();
        GoogleMapsFlutterPlatform.instance = maps;
        phone.at = metresFrom(
          pickupHome,
          north: -(metres ?? 0),
          east: (metres ?? 0) * .7,
        );
        final stand = SpotStand(tester)..maps = maps;
        await stand.open(
          used: [usedAt(pickupHome)],
          walk: metres == null
              ? null
              : FakeWalk(
                  settings: const PickupWalkSettings(on: true, maxMeters: 2000),
                ),
        );
        await stand.settle(12);
        final zoom = maps.camera!.zoom;
        if (zoomed != null) {
          expect(zoom, closeTo(zoomed, .001), reason: '$metres');
        } else {
          expect(zoom, inExclusiveRange(16.2, 17.7));
          final dot = maps.placeOf(phone.at, const Size(402, 874));
          expect(dot.dx, inInclusiveRange(30, 372));
          expect(dot.dy, inInclusiveRange(150, 534 - 30));
          // A dash is 12 points long at the zoom the map ends at.
          final dash = stand.map.polylines!.firstWhere(
            (l) => l.polylineId.value == 'walk-0',
          );
          final ends = [
            for (final p in [dash.points.first, dash.points.last])
              maps.placeOf(p, const Size(402, 874)),
          ];
          expect((ends[1] - ends[0]).distance, closeTo(12, .5));
        }
        // The pin still stands on its ground, and state 1 stays.
        final pin = maps.placeOf(pickupHome, const Size(402, 874));
        expect(pin.dx, closeTo(201, .5));
        expect(pin.dy, closeTo(874 * .34, .5));
        expect(_key('used-card'), findsOneWidget);
        expect(stand.repriced, isEmpty);
        await stand.close();
      }
    });

    testWidgets('setting off, or farther than the zone allows: not asked', (
      tester,
    ) async {
      phone.at = far;
      for (final settings in const [
        PickupWalkSettings.off,
        PickupWalkSettings(on: true, maxMeters: 100),
      ]) {
        final walk = FakeWalk(settings: settings);
        final stand = SpotStand(tester);
        await stand.open(used: [usedAt(pickupHome)], walk: walk);
        expect(walk.asked, isEmpty, reason: '${settings.on}');
        expect(_key('walk-minutes'), findsNothing);
        await stand.close();
      }
    });

    testWidgets('no answer, or no permission: nothing shown, never asked for '
        'the permission', (tester) async {
      phone.at = far;
      final walk = FakeWalk()..fails = true;
      var stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)], walk: walk);
      expect(_key('walk-minutes'), findsNothing);
      expect(_key('used-card'), findsOneWidget);
      await stand.close();
      phone.permission = LocationPermission.denied;
      walk
        ..fails = false
        ..asked.clear();
      stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)], walk: walk);
      expect(walk.asked, isEmpty);
      expect(phone.prompts, 0);
      await stand.close();
    });

    testWidgets('a late answer after the pin moved is dropped', (tester) async {
      phone.at = far;
      final walk = FakeWalk()..wait = Completer<void>();
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)], walk: walk);
      await stand.startDrag(north: 80);
      walk.wait!.complete();
      await stand.endDrag();
      expect(_key('walk-minutes'), findsNothing);
      expect(stand.map.polylines, isEmpty);
      await stand.close();
    });
  });

  testWidgets('at rest nothing is sent to the map: no camera, no padding, no '
      'build', (tester) async {
    CustomGoogleMap.debugWaitForMaps = false;
    final old = GoogleMapsFlutterPlatform.instance;
    addTearDown(() {
      CustomGoogleMap.debugWaitForMaps = null;
      GoogleMapsFlutterPlatform.instance = old;
    });
    phone.at = far;
    for (final used in [true, false]) {
      final maps = CountingMaps();
      GoogleMapsFlutterPlatform.instance = maps;
      final stand = SpotStand(tester)..maps = maps;
      await stand.open(
        used: used ? [usedAt(pickupHome)] : const [],
        walk: FakeWalk(),
      );
      // It opens where the streets are in the phone already, then comes
      // closer in one move.
      expect(maps.firstZoom, 16.2);
      await stand.settle(20);
      expect(maps.cameraUpdates, hasLength(1));
      expect(maps.camera!.zoom, greaterThan(16.3));
      maps.calls.clear();
      var builds = 0;
      debugOnRebuildDirtyWidget = (_, _) => builds++;
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      debugOnRebuildDirtyWidget = null;
      expect(
        tester.state<SmallGlobeState>(find.byType(SmallGlobe)).turning,
        isTrue,
      );
      expect(maps.calls, isEmpty);
      expect(builds, 0);
      await stand.close();
    }
  });

  group('the globe', () {
    for (final (phone, web) in [
      (TargetPlatform.iOS, false),
      (TargetPlatform.android, false),
      (TargetPlatform.iOS, true),
    ]) {
      testWidgets(
        '${web ? 'web' : phone}: globe at the top right on the arrow\'s line, '
        'location button on the logo\'s line, the logo from 21, in every '
        'state',
        (tester) async {
          debugDefaultTargetPlatformOverride = phone;
          LogoOverSheet.web = web;
          addTearDown(() => LogoOverSheet.web = false);
          for (final (used, size, top) in [
            (true, const Size(402, 874), 62.0),
            (false, const Size(402, 874), 62.0),
            (false, const Size(360, 740), 24.0),
            (true, const Size(320, 568), 20.0),
            (false, const Size(430, 932), 59.0),
          ]) {
            final stand = SpotStand(tester);
            await stand.open(
              size: size,
              padding: FakeViewPadding(top: top, bottom: top > 40 ? 34 : 0),
              used: used ? [usedAt(pickupHome)] : const [],
            );
            final places = <Rect>[];
            void check(String when) {
              final sheet = tester.getRect(_key('sheet'));
              final padding = stand.map.livePadding!.value;
              expect(padding.left + LogoOverSheet.ownLeft, 21, reason: when);
              expect(padding.right, padding.left, reason: 'the middle stays');
              if (phone == TargetPlatform.iOS && !web) {
                // The iPhone leaves 6 under the logo itself.
                expect(padding.bottom, closeTo(size.height - sheet.top, 1));
                expect(LogoOverSheet.logoMiddle, closeTo(16.65, .01));
              }
              final picture = tester.getRect(find.byType(SmallGlobe));
              final globe = Rect.fromCenter(
                center: picture.center,
                width: SmallGlobe.earthDiameter,
                height: SmallGlobe.earthDiameter,
              );
              expect(globe.width, closeTo(26.62, .01));
              // One straight line through the globe and the location button
              // (the button is rounded to whole pixels, here 44 for 44.67).
              expect(
                globe.center.dx,
                closeTo(tester.getRect(_key('my-location')).center.dx, .34),
              );
              expect(
                globe.center.dy,
                closeTo(tester.getRect(_key('back')).center.dy, .01),
              );
              expect(globe.top, greaterThan(top));
              places.add(globe);
              final touchGlobe = tester.getRect(_key('layers'));
              expect(touchGlobe.height, closeTo(44, .01));
              expect(touchGlobe.width, closeTo(44, .01));
              expect(
                touchGlobe.inflate(.01).expandToInclude(globe),
                touchGlobe.inflate(.01),
              );
              // The round button of the searching screen, 7 % smaller.
              final here = tester.getRect(_key('my-location'));
              expect(here.width, closeTo(134 / 3, 1));
              expect(here.height, closeTo(here.width, .01));
              expect(here.width, greaterThanOrEqualTo(44));
              expect(size.width - here.right, closeTo(16, .01));
              // In a browser it stands over Google's legal text.
              expect(
                sheet.top - here.bottom,
                closeTo(16 + (web ? 10 : 0), .01),
              );
              // round_button_middle_test proves its middle, pixel by pixel.
              final sign = tester.widget<Icon>(
                find.descendant(
                  of: _key('my-location'),
                  matching: find.byIcon(Icons.my_location_rounded),
                ),
              );
              expect(sign.size, 22);
            }

            check('at rest');
            await stand.startDrag(north: 40);
            check('the map moves');
            await stand.endDrag();
            await tester.tap(_key('handle'));
            for (var i = 0; i < 30; i++) {
              await tester.pump(const Duration(milliseconds: 16));
              check('the sheet goes up, frame $i');
            }
            for (final place in places) {
              expect(
                (place.center - places.first.center).distance,
                lessThan(.01),
                reason: 'the globe stays',
              );
            }
            await stand.close();
          }
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }

    testWidgets('does what the button did', (tester) async {
      final handle = tester.ensureSemantics();
      final stand = SpotStand(tester);
      await stand.open();
      expect(stand.map.mapType, MapType.normal);
      await tester.tap(_key('layers'));
      await tester.pump();
      expect(stand.map.mapType, MapType.hybrid);
      expect(find.bySemanticsLabel('Satellite view'), findsOneWidget);
      await tester.tap(_key('layers'));
      await tester.pump();
      expect(stand.map.mapType, MapType.normal);
      handle.dispose();
      await stand.close();
    });
  });

  group('pulled up', () {
    testWidgets('at rest only the picture; then destination, stops, bags, '
        'payment, promotion', (tester) async {
      final stand = SpotStand(tester);
      await stand.open(
        used: [usedAt(pickupHome)],
        stops: const ['Odenplan, Stockholm'],
        entrances: true,
        fare: const SetPickupFare(
          totalKr: 231,
          discountKr: 20,
          promotionPercent: 10,
          quoteId: 'q1',
          lockMeters: 300,
        ),
      );
      double tall(String name) => tester
          .getSize(
            find
                .ancestor(of: _key(name), matching: find.byType(SizeTransition))
                .first,
          )
          .height;
      for (final row in ['destination', 'spots', 'bags-row', 'pay-row']) {
        expect(tall(row), 0, reason: row);
      }
      await tester.tap(_key('handle'));
      await stand.settle(6);
      for (final row in ['destination', 'spots', 'bags-row', 'pay-row']) {
        expect(tall(row), greaterThan(20), reason: row);
      }
      expect(find.text('Hovslagarvägen 5'), findsOneWidget);
      expect(find.text('via Odenplan'), findsOneWidget);
      expect(_key('promotion'), findsOneWidget);
      await tester.tap(_key('bags-1'));
      await tester.pump();
      await tester.tap(_key('confirm'));
      await stand.settle();
      expect(stand.result!.bagLevel, 1);
      await stand.close();
    });
  });

  group('the reserved amount (owner 2026-12-23)', () {
    testWidgets('not on this screen, and never told as seen', (tester) async {
      final stand = SpotStand(tester);
      await stand.open(
        fare: const SetPickupFare(
          totalKr: 231,
          quoteId: 'q1',
          lockMeters: 300,
          cardHold: cardHold,
        ),
        payment: const SetPickupPayment(
          brand: 'card',
          name: 'Visa',
          detail: '•••• 4242',
        ),
      );
      await tester.tap(_key('handle'));
      await stand.settle(6);
      expect(find.textContaining('reserve'), findsNothing);
      await tester.tap(_key('confirm'));
      await stand.settle();
      expect(stand.result, isNotNull);
      expect(stand.result!.cardHoldShown, isNull);
      await stand.close();
    });
  });

  testWidgets('RULE 0: the driver gets the same point and address as with '
      'the old look', (tester) async {
    final results = <SetPickupResult>[];
    for (final look in [false, true]) {
      SetPickupPage.spotLook = look;
      addTearDown(() => SetPickupPage.spotLook = true);
      final stand = SpotStand(tester);
      await stand.open(used: [usedAt(pickupHome)]);
      stand.newPrice = (_) =>
          const SetPickupFare(totalKr: 245, quoteId: 'q2', lockMeters: 300);
      await stand.startDrag(north: 420, east: 35);
      await stand.endDrag();
      await tester.tap(_key('confirm'));
      await stand.settle();
      results.add(stand.result!);
      await stand.close();
    }
    // Below a decimetre: the two looks open at another zoom, so the drag of
    // the test ends some millimetres apart.
    expect(
      results[1].position.latitude,
      closeTo(results[0].position.latitude, 1e-6),
    );
    expect(
      results[1].position.longitude,
      closeTo(results[0].position.longitude, 1e-6),
    );
    expect(results[1].address, results[0].address);
    expect(results[1].address, 'Klockarvägen 47, 151 38 Södertälje, Sweden');
    expect(results[1].fareQuoteId, results[0].fareQuoteId);
    expect(results[1].fareTotalKr, results[0].fareTotalKr);
    expect(results[1].keptQuote, results[0].keptQuote);
  });

  // Owner 2026-12-23: the button goes to the exact place, also from far out.
  for (final (from, to) in [(12.0, 16.0), (18.0, 18.0)]) {
    testWidgets('My location from zoom $from: the own place at $to, in one '
        'move, the pin on it', (tester) async {
      phone.at = metresFrom(pickupHome, north: 40);
      final previous = GoogleMapsFlutterPlatform.instance;
      final maps = DrawingMaps();
      GoogleMapsFlutterPlatform.instance = maps;
      CustomGoogleMap.debugWaitForMaps = false;
      addTearDown(() {
        GoogleMapsFlutterPlatform.instance = previous;
        CustomGoogleMap.debugWaitForMaps = null;
      });
      final stand = SpotStand(tester)..maps = maps;
      await stand.open();
      final id = maps.createdIds.last;
      final far = CameraPosition(target: maps.camera!.target, zoom: from);
      maps
        ..show(far)
        ..emit(CameraMoveEvent(id, far))
        ..emit(CameraIdleEvent(id));
      await stand.settle();
      maps.cameraUpdates.clear();
      await tester.tap(_key('my-location'));
      await stand.settle();
      expect(maps.cameraUpdates, hasLength(1));
      expect(maps.camera!.zoom, to);
      await tester.tap(_key('confirm'));
      await stand.settle();
      expect(
        pickupSpotDistanceM(stand.result!.position, phone.at),
        lessThan(3),
      );
      await stand.close();
    });
  }

  for (final look in [true, false]) {
    for (final way in ['a drag', 'My location']) {
      testWidgets('back inside the circle by $way: the address is the '
          "circle's again, not the street outside (${look ? 'new' : 'old'} "
          'look)', (tester) async {
        SetPickupPage.spotLook = look;
        addTearDown(() => SetPickupPage.spotLook = true);
        phone.at = metresFrom(pickupHome, north: 4);
        final stand = SpotStand(tester);
        await stand.open();
        stand.newPrice = (_) =>
            const SetPickupFare(totalKr: 245, quoteId: 'q2', lockMeters: 300);
        stand.geocoder.street = 'Karlslundsgatan 30, 151 38 Södertälje, Sweden';
        await stand.startDrag(north: 600);
        await stand.endDrag();
        expect(find.textContaining('Karlslundsgatan 30'), findsWidgets);
        if (way == 'a drag') {
          await stand.startDrag(north: -580);
          await stand.endDrag();
        } else {
          await tester.tap(
            look ? _key('my-location') : find.byIcon(Icons.my_location_rounded),
          );
          await stand.settle();
        }
        await tester.tap(_key('confirm'));
        await stand.settle();
        expect(
          stand.result!.address,
          'Klockarvägen 37, 151 38 Södertälje, Sweden',
        );
        expect(
          pickupSpotDistanceM(stand.result!.position, pickupHome),
          lessThan(30),
        );
        expect(stand.result!.fareQuoteId, 'q1');
        await stand.close();
      });
    }
  }

  testWidgets('the back arrow goes back without a booking', (tester) async {
    final stand = SpotStand(tester);
    await stand.open();
    await tester.tap(_key('back'));
    await stand.settle();
    expect(stand.closed, isTrue);
    expect(stand.result, isNull);
    await stand.close();
  });

  group('small phones, large text, long names', () {
    const long =
        'Stora Badhusgatan och Lilla Nygatan 118 B, 151 38 Södertälje, Sweden';
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.35),
      (Size(320, 568), 2.0),
      (Size(402, 874), 2.0),
      (Size(402, 874), 3.0),
    ]) {
      for (final lang in ['en', 'sv', 'fr']) {
        testWidgets('$size text $text $lang', (tester) async {
          L10n.use(lang);
          phone.at = far;
          for (final used in [true, false]) {
            final stand = SpotStand(tester);
            await stand.open(
              size: size,
              padding: const FakeViewPadding(top: 20),
              text: text,
              locale: Locale(lang),
              address: long,
              used: used ? [usedAt(pickupHome, long)] : const [],
              walk: FakeWalk(minutes: 12),
            );
            expect(tester.takeException(), isNull);
            expect(_key('used-card'), used ? findsOneWidget : findsNothing);
            final screen = Offset.zero & size;
            for (final name in ['confirm', 'back', 'layers', 'label']) {
              final box = tester.getRect(_key(name));
              expect(
                screen.expandToInclude(box),
                screen,
                reason: '$name is cut: $box',
              );
            }
            expect(
              tester
                  .getRect(_key('back'))
                  .overlaps(tester.getRect(_key('label'))),
              isFalse,
            );
            if (used) {
              expect(
                tester
                    .getRect(_key('search'))
                    .overlaps(
                      tester.getRect(
                        find.text(
                          AppLocalizations.of(
                            tester.element(_key('sheet')),
                          )!.confirmPickupSpot,
                        ),
                      ),
                    ),
                isFalse,
              );
            }
            await stand.close();
          }
        });
      }
    }
  });
}
