// PICKUP-CIRCLE-300 (owner order 2026-12-14, verbatim): "On set location,
// put like circle of 300 meters. When location set location change,
// doesn't change the price, and also doesn't make a call from Google. It
// only make a call after 300 meters."
//
// Set pickup draws a circle of the quote's radius (Quote.pickupLockMeters,
// contract.json#pickupLock.circle) around the point the shown price was
// quoted for. Inside it a pin move asks no new price and no address (no
// Google call) and keeps the address text and the price; Confirm books the
// same quote at the pin. Outside it the pin is looked up and re-priced as
// before.
//
// Owner FINAL 2026-12-14 ("The circle must stay around the first
// location"): a re-quote outside never moves the circle (it used to become
// the centre of a new 300 m circle); back inside the FIRST circle, the
// first price shows and Confirm books the first quote again.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_spot.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_circle.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';

const _start = LatLng(59.3326, 18.0649);

/// 1 m of latitude in degrees (R = 6371008.8 m).
const _degPerMeter = 1 / 111195.08;

class _CountingGeocoder extends AppGeocoding {
  int reverseCalls = 0;
  int forwardCalls = 0;
  Completer<void>? wait;
  final List<LatLng> reversePoints = [];

  /// The street of a point; null: 'Vasagatan 10' everywhere.
  String Function(LatLng at)? streetAt;

  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) {
    reverseCalls += 1;
    final at = LatLng(latitude, longitude);
    reversePoints.add(at);
    final street = streetAt?.call(at) ?? 'Vasagatan 10';
    final wait = this.wait;
    if (wait != null) return wait.future.then((_) => street);
    return Future.value(street);
  }

  @override
  Future<PlaceResult?> geocodeAddress(String address) {
    forwardCalls += 1;
    return Future.value(null);
  }
}

/// Not an airport test: Set pickup's airport check gets no airports (the
/// app's own list would call the real server from the test).
final _noAirports = AirportRepository(get: (_) async => {'items': []});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _CountingGeocoder geocoder;
  late List<LatLng> quoteCalls;
  SetPickupResult? result;
  // The camera Set pickup opened with (the map's initialPosition follows
  // the pin after a re-quote, so it is read once).
  late CameraPosition opening;

  Future<void> open(
    WidgetTester tester, {
    int lockMeters = 300,
    String address = 'Drottninggatan 1',
    Completer<void>? wait,
    LatLng? home,
  }) async {
    geocoder = _CountingGeocoder()..wait = wait;
    quoteCalls = <LatLng>[];
    result = null;
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await SetPickupPage.open(
                  context,
                  initialPosition: _start,
                  initialAddress: address,
                  destinationAddress: 'Odenplan',
                  destinationPosition: const LatLng(59.3429, 18.0496),
                  ride: const SetPickupRide(
                    rideId: 'movera',
                    name: 'Movera',
                    image: 'movera',
                    seats: 4,
                    etaMin: 5,
                    tripMinutes: 12,
                    pickupMinutes: 5,
                  ),
                  fare: SetPickupFare(
                    totalKr: 231,
                    currency: 'SEK',
                    quoteId: 'q-first',
                    lockMeters: lockMeters,
                  ),
                  payment: const SetPickupPayment(
                    brand: 'cash',
                    name: 'Cash',
                    detail: '',
                  ),
                  brandMark: (_) => const Icon(Icons.credit_card_rounded),
                  // Another method; the price shown was not for it.
                  onChangePayment: () async => const SetPickupPayment(
                    brand: 'card:pm_visa',
                    name: 'Visa',
                    detail: '',
                    newPrice: true,
                  ),
                  onRequote: (pin) async {
                    quoteCalls.add(pin);
                    return const SetPickupFare(
                      totalKr: 245,
                      currency: 'SEK',
                      quoteId: 'q-new',
                      lockMeters: 300,
                    );
                  },
                  geocoding: geocoder,
                  home: home,
                  spotsController: PickupSpotsController(store: _NoPickups()),
                  airports: _noAirports,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('set-pickup-confirm')), findsOneWidget);
    opening = tester
        .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
        .initialPosition!;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  }

  CustomGoogleMap map(WidgetTester tester) =>
      tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));

  /// Drags the map so the PIN rests [meters] north of the opening pickup:
  /// the camera moves by the same amount at the opening zoom (the pin sits
  /// a fixed number of pixels above the camera target).
  Future<void> movePinNorth(WidgetTester tester, double meters) async {
    final m = map(tester);
    m.onCameraMoveStarted!();
    m.onCameraMove!(
      CameraPosition(
        target: LatLng(
          opening.target.latitude + meters * _degPerMeter,
          opening.target.longitude,
        ),
        zoom: opening.zoom,
      ),
    );
    m.onCameraIdle!();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapConfirm(WidgetTester tester) async {
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-confirm')),
      warnIfMissed: false,
    );
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a circle of the quote radius is drawn around the first pickup', (
    tester,
  ) async {
    await open(tester);
    final circles = map(tester).circles ?? const <Circle>{};
    expect(circles, hasLength(1));
    final circle = circles.single;
    expect(circle.circleId, const CircleId('set-pickup-circle'));
    expect(circle.radius, 300);
    expect(circle.center.latitude, closeTo(_start.latitude, 1e-9));
    expect(circle.center.longitude, closeTo(_start.longitude, 1e-9));
    await close(tester);
  });

  testWidgets('radius 0 (off): no circle, every move re-priced as before', (
    tester,
  ) async {
    await open(tester, lockMeters: 0);
    expect(map(tester).circles ?? const <Circle>{}, isEmpty);
    await movePinNorth(tester, 100);
    expect(quoteCalls, hasLength(1));
    expect(geocoder.reverseCalls, 1);
    await close(tester);
  });

  testWidgets(
    'moving the pin 100 m: zero quote calls, zero geocode calls, same address '
    'and price; Confirm books the same quote at the moved pin',
    (tester) async {
      await open(tester);
      await movePinNorth(tester, 100);
      await tester.pump(const Duration(seconds: 2));
      expect(quoteCalls, isEmpty);
      expect(geocoder.reverseCalls, 0);
      expect(geocoder.forwardCalls, 0);
      expect(find.textContaining('Drottninggatan 1'), findsWidgets);
      expect(find.byKey(const ValueKey('set-pickup-requoting')), findsNothing);
      // Design A: the price stays the chosen one (nothing on the button).
      expect(
        find.byKey(const ValueKey('set-pickup-confirm-price')),
        findsNothing,
      );
      await tapConfirm(tester);
      expect(result, isNotNull);
      expect(result!.fareQuoteId, 'q-first');
      expect(result!.fareTotalKr, 231);
      expect(result!.keptQuote, isTrue);
      expect(result!.address, contains('Drottninggatan 1'));
      expect(
        (result!.position.latitude - _start.latitude) / _degPerMeter,
        closeTo(100, 2),
      );
      expect(quoteCalls, isEmpty);
      expect(geocoder.reverseCalls, 0);
      await close(tester);
    },
  );

  testWidgets(
    'moving the pin 400 m: one quote call and one geocode call; the circle '
    'stays around the FIRST pickup',
    (tester) async {
      await open(tester);
      await movePinNorth(tester, 400);
      await tester.pump(const Duration(seconds: 2));
      expect(quoteCalls, hasLength(1));
      expect(geocoder.reverseCalls, 1);
      expect(
        (quoteCalls.single.latitude - _start.latitude) / _degPerMeter,
        closeTo(400, 2),
      );
      final circle = (map(tester).circles ?? const <Circle>{}).single;
      expect(circle.center.latitude, closeTo(_start.latitude, 1e-9));
      expect(circle.center.longitude, closeTo(_start.longitude, 1e-9));
      // 350 m: 50 m from the new price's point but outside the FIRST
      // circle: priced again (before, this was "inside the new circle").
      await movePinNorth(tester, 350);
      await tester.pump(const Duration(seconds: 2));
      expect(quoteCalls, hasLength(2));
      expect(
        (map(tester).circles ?? const <Circle>{}).single.center.latitude,
        closeTo(_start.latitude, 1e-9),
      );
      await tapConfirm(tester);
      expect(result!.fareQuoteId, 'q-new');
      expect(result!.keptQuote, isFalse);
      await close(tester);
    },
  );

  testWidgets(
    'back inside the FIRST circle after a re-quote: no call, the first '
    'price shows again and Confirm books the first quote at the pin',
    (tester) async {
      await open(tester);
      await movePinNorth(tester, 400);
      await tester.pump(const Duration(seconds: 2));
      expect(quoteCalls, hasLength(1));
      await movePinNorth(tester, 100);
      await tester.pump(const Duration(seconds: 2));
      expect(quoteCalls, hasLength(1));
      expect(geocoder.reverseCalls, 1);
      await tapConfirm(tester);
      expect(result!.fareQuoteId, 'q-first');
      expect(result!.fareTotalKr, 231);
      expect(result!.keptQuote, isTrue);
      expect(
        (result!.position.latitude - _start.latitude) / _degPerMeter,
        closeTo(100, 2),
      );
      await close(tester);
    },
  );

  /// The tests that use it open with the look below.
  void lookWithPayment() {
    // Owner 2026-12-23 (decision 237): the payment opens from here only
    // at an airport; elsewhere it is only to read.
    SetPickupPage.spotLook = false;
    addTearDown(() => SetPickupPage.spotLook = true);
  }

  Future<void> changeMethod(WidgetTester tester) async {
    await tester.drag(
      find.byKey(const ValueKey('set-pickup-confirm')),
      const Offset(0, -500),
      warnIfMissed: false,
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const ValueKey('set-pickup-pay-row')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'another method, the pin inside the circle: one new price, asked at the '
    'first pickup; the circle stays and Confirm books the new price',
    (tester) async {
      lookWithPayment();
      await open(tester);
      await movePinNorth(tester, 100);
      await changeMethod(tester);
      expect(quoteCalls, [_start]);
      final circle = (map(tester).circles ?? const <Circle>{}).single;
      expect(circle.center.latitude, closeTo(_start.latitude, 1e-9));
      // Still free inside the circle.
      await movePinNorth(tester, 150);
      expect(quoteCalls, hasLength(1));
      await tapConfirm(tester);
      expect(result!.fareQuoteId, 'q-new');
      expect(result!.fareTotalKr, 245);
      expect(result!.keptQuote, isTrue);
      await close(tester);
    },
  );

  testWidgets(
    'another method, the pin outside the circle: priced at the pin; back '
    "inside the first price (the other method's) never comes back",
    (tester) async {
      lookWithPayment();
      await open(tester);
      await movePinNorth(tester, 400);
      expect(quoteCalls, hasLength(1));
      await changeMethod(tester);
      expect(quoteCalls, hasLength(2));
      expect(
        (quoteCalls.last.latitude - _start.latitude) / _degPerMeter,
        closeTo(400, 2),
      );
      await movePinNorth(tester, 50);
      expect(quoteCalls, hasLength(3));
      expect(quoteCalls.last, _start);
      await tapConfirm(tester);
      expect(result!.fareQuoteId, 'q-new');
      await close(tester);
    },
  );

  // The owner's iPhone, 2026-12-23: the pin on Klockarvägen 37 inside the
  // circle, with the street of a place outside it. That text went with the
  // booking to the driver.
  group('back inside the circle the address is the circle\'s again', () {
    testWidgets('by a drag, together with the first price', (tester) async {
      await open(tester);
      await movePinNorth(tester, 600);
      expect(find.textContaining('Vasagatan 10'), findsWidgets);
      await movePinNorth(tester, 40);
      expect(find.textContaining('Vasagatan 10'), findsNothing);
      await tapConfirm(tester);
      expect(result?.address, 'Drottninggatan 1');
      expect(result?.fareQuoteId, 'q-first');
      expect(geocoder.reverseCalls, 1, reason: 'none for the way back');
      await close(tester);
    });

    testWidgets('by My location', (tester) async {
      final before = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = _Here(
        LatLng(_start.latitude + 20 * _degPerMeter, _start.longitude),
      );
      addTearDown(() => GeolocatorPlatform.instance = before);
      await open(tester);
      await movePinNorth(tester, 600);
      await tester.tap(find.byKey(const ValueKey('set-pickup-my-location')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tapConfirm(tester);
      expect(result?.address, 'Drottninggatan 1');
      expect(setPickupCircleMeters(result!.position, _start), closeTo(20, 1));
      await close(tester);
    });

    testWidgets('also while the street outside is still looked up', (
      tester,
    ) async {
      await open(tester);
      final late = geocoder.wait = Completer<void>();
      await movePinNorth(tester, 600);
      await movePinNorth(tester, 40);
      late.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tapConfirm(tester);
      expect(result?.address, 'Drottninggatan 1');
      await close(tester);
    });

    for (final way in ['a drag', 'My location']) {
      testWidgets('by $way after a spot chosen outside', (tester) async {
        final before = GeolocatorPlatform.instance;
        GeolocatorPlatform.instance = _Here(
          LatLng(_start.latitude + 20 * _degPerMeter, _start.longitude),
        );
        addTearDown(() => GeolocatorPlatform.instance = before);
        await open(tester);
        await movePinNorth(tester, 600);
        await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(
          find.byKey(const ValueKey('set-pickup-spot-entrance-main')),
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.textContaining('Vasagatan 10'), findsWidgets);
        if (way == 'a drag') {
          await movePinNorth(tester, 40);
        } else {
          await tester.tap(
            find.byKey(const ValueKey('set-pickup-my-location')),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
        await tapConfirm(tester);
        expect(result?.address, 'Drottninggatan 1');
        expect(result?.fareQuoteId, 'q-first');
        expect(setPickupCircleMeters(result!.position, _start), lessThan(50));
        await close(tester);
      });
    }

    testWidgets('by a spot that is inside, chosen from outside', (
      tester,
    ) async {
      await open(
        tester,
        home: LatLng(_start.latitude + 200 * _degPerMeter, _start.longitude),
      );
      await movePinNorth(tester, 400);
      await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final near = find.byKey(const ValueKey('set-pickup-spot-home'));
      await tester.ensureVisible(near);
      await tester.pump();
      await tester.tap(near);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tapConfirm(tester);
      expect(result?.address, 'Drottninggatan 1 – Near Home');
      expect(result?.fareQuoteId, 'q-first');
      await close(tester);
    });

    testWidgets('opened without a known street, out and back while it is '
        'looked up: the street inside is asked', (tester) async {
      final late = Completer<void>();
      await open(tester, address: 'Current location', wait: late);
      await movePinNorth(tester, 600);
      await movePinNorth(tester, 40);
      late.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tapConfirm(tester);
      expect(result?.address, 'Vasagatan 10');
      expect(setPickupCircleMeters(result!.position, _start), closeTo(40, 1));
      expect(
        geocoder.reversePoints.last.latitude,
        closeTo(result!.position.latitude, 1e-9),
      );
      await close(tester);
    });

    // Small find 2026-12-23 (supervisor on #915, set_pickup_lock.dart:50):
    // opened without a known street, left before the lookup answers, then a
    // spot inside the circle tapped from outside: it carried the street
    // looked up outside. The street of the spot is asked instead.
    testWidgets('opened without a known street, a spot inside chosen from '
        'outside: named with its own street, not the one outside', (
      tester,
    ) async {
      final late = Completer<void>();
      final home = LatLng(
        _start.latitude + 200 * _degPerMeter,
        _start.longitude,
      );
      await open(tester, address: 'Current location', wait: late, home: home);
      geocoder.streetAt = (at) => setPickupCircleMeters(at, _start) > 300
          ? 'Vasagatan 10'
          : 'Klockarvägen 37';
      await movePinNorth(tester, 400);
      late.complete();
      await tester.pump(const Duration(milliseconds: 100));
      geocoder.wait = null;
      expect(find.textContaining('Vasagatan 10'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final near = find.byKey(const ValueKey('set-pickup-spot-home'));
      await tester.ensureVisible(near);
      await tester.pump();
      await tester.tap(near);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tapConfirm(tester);
      expect(result?.address, isNot(contains('Vasagatan')));
      expect(result?.address, 'Klockarvägen 37 – Near Home');
      expect(result?.fareQuoteId, 'q-first');
      expect(
        setPickupCircleMeters(geocoder.reversePoints.last, home),
        lessThan(1),
        reason: 'the street is asked for the spot',
      );
      await close(tester);
    });

    testWidgets('outside it stays the street outside', (tester) async {
      await open(tester);
      await movePinNorth(tester, 600);
      await tapConfirm(tester);
      expect(result?.address, 'Vasagatan 10');
      expect(result?.fareQuoteId, 'q-new');
      await close(tester);
    });
  });
}

class _NoPickups implements PreviousPickupsStore {
  @override
  Future<List<PreviousPickup>> read() async => const [];

  @override
  Future<void> write(List<PreviousPickup> pickups) async {}
}

/// The phone stands at [at], its position allowed.
class _Here extends GeolocatorPlatform {
  _Here(this.at);

  final LatLng at;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: at.latitude,
    longitude: at.longitude,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}
