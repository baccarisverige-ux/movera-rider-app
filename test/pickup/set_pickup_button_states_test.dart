// PICKUP-CIRCLE-300, owner FINAL spec 2026-12-14 (verbatim): "First, if he
// set outside of 300, you write calculation with 3 point, like moving the
// 3 points like it's loading. Then you show pickup, confirm pickup, and
// beside you write the price for 3-4 seconds. Then the price disappear and
// confirm pickup only."
//
// The Confirm button: normally "Confirm and pay", no price. When the pin
// rests outside the circle: "Calculating" with three moving dots while the
// new price comes; then "Confirm and pay · 245 kr" for 4 s; then "Confirm
// pickup" only. A tap continues in every state.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import '../ride_selection/real_fonts.dart';

const _start = LatLng(59.3326, 18.0649);
const _degPerMeter = 1 / 111195.08;

class _Geo extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Vasagatan 10');
}

/// Not an airport test: Set pickup's airport check gets no airports (the
/// app's own list would call the real server from the test).
final _noAirports = AirportRepository(get: (_) async => {'items': []});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadAppInter();
  });
  setUp(() {
    L10n.use('en');
    SetPickupPage.optionA = true;
  });

  late Completer<SetPickupFare?> answer;
  SetPickupResult? result;
  var closed = false;

  Future<void> open(WidgetTester tester) async {
    answer = Completer<SetPickupFare?>();
    result = null;
    closed = false;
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
                  initialAddress: 'Drottninggatan 1',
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
                  fare: const SetPickupFare(
                    totalKr: 231,
                    currency: 'SEK',
                    quoteId: 'q-first',
                    lockMeters: 300,
                  ),
                  payment: const SetPickupPayment(
                    // The words with "pay" are for every other way to pay
                    // (decision 248; pay_in_car_note_test).
                    brand: 'apple',
                    name: 'Apple Pay',
                    detail: '',
                  ),
                  brandMark: (_) => const Icon(Icons.credit_card_rounded),
                  onRequote: (_) => answer.future,
                  geocoding: _Geo(),
                  airports: _noAirports,
                );
                closed = true;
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
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  }

  Future<void> movePinNorth(WidgetTester tester, double meters) async {
    final m = tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
    final o = m.initialPosition!;
    m.onCameraMoveStarted!();
    m.onCameraMove!(
      CameraPosition(
        target: LatLng(
          o.target.latitude + meters * _degPerMeter,
          o.target.longitude,
        ),
        zoom: o.zoom,
      ),
    );
    m.onCameraIdle!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  String label(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('set-pickup-confirm-label')))
      .data!;
  bool priceShown() => find
      .byKey(const ValueKey('set-pickup-confirm-price'))
      .evaluate()
      .isNotEmpty;
  bool calculating() => find
      .byKey(const ValueKey('set-pickup-confirm-calculating'))
      .evaluate()
      .isNotEmpty;
  VoidCallback? onPressed(WidgetTester tester) => tester
      .widget<FilledButton>(find.byKey(const ValueKey('set-pickup-confirm')))
      .onPressed;
  List<double> dots(WidgetTester tester) => [
    for (var i = 0; i < 3; i++)
      tester
          .widget<Opacity>(find.byKey(ValueKey('set-pickup-calc-dot-$i')))
          .opacity,
  ];

  Future<void> tapConfirm(WidgetTester tester) async {
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-confirm')),
      warnIfMissed: false,
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('normal: "Confirm and pay", no price; inside the circle too', (
    tester,
  ) async {
    await open(tester);
    expect(label(tester), 'Confirm and pay');
    expect(priceShown(), isFalse);
    expect(calculating(), isFalse);
    await movePinNorth(tester, 100);
    await tester.pump(const Duration(seconds: 5));
    expect(label(tester), 'Confirm and pay');
    expect(priceShown(), isFalse);
    expect(calculating(), isFalse);
    expect(onPressed(tester), isNotNull);
    await close(tester);
  });

  testWidgets(
    'outside the circle: "Calculating" with three moving dots, tappable; '
    'then "Confirm and pay · 245 kr" for 4 s; then "Confirm and pay" only',
    (tester) async {
      await open(tester);
      await movePinNorth(tester, 400);
      expect(calculating(), isTrue);
      expect(label(tester), 'Calculating');
      expect(priceShown(), isFalse);
      expect(onPressed(tester), isNotNull, reason: 'a tap continues');
      final before = dots(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(dots(tester), isNot(before), reason: 'the dots move');

      answer.complete(
        const SetPickupFare(totalKr: 245, currency: 'SEK', quoteId: 'q-new'),
      );
      await tester.pump();
      await tester.pump();
      expect(calculating(), isFalse);
      expect(priceShown(), isTrue);
      expect(find.textContaining('Confirm and pay'), findsWidgets);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('set-pickup-confirm-price')),
            )
            .data,
        ' · 245 kr',
      );
      expect(onPressed(tester), isNotNull);
      await tester.pump(const Duration(milliseconds: 3900));
      expect(priceShown(), isTrue, reason: 'still within 4 s');
      await tester.pump(const Duration(milliseconds: 200));
      expect(priceShown(), isFalse, reason: 'gone after 4 s');
      expect(label(tester), 'Confirm and pay');
      expect(onPressed(tester), isNotNull);
      await close(tester);
    },
  );

  testWidgets('a tap while calculating continues with the new price', (
    tester,
  ) async {
    await open(tester);
    await movePinNorth(tester, 400);
    expect(calculating(), isTrue);
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-confirm')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 300));
    answer.complete(
      const SetPickupFare(totalKr: 245, currency: 'SEK', quoteId: 'q-new'),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(closed, isTrue);
    expect(result, isNotNull);
    expect(result!.fareQuoteId, 'q-new');
    expect(result!.fareTotalKr, 245);
    await close(tester);
  });

  testWidgets('a tap while the price shows continues', (tester) async {
    await open(tester);
    await movePinNorth(tester, 400);
    answer.complete(
      const SetPickupFare(totalKr: 245, currency: 'SEK', quoteId: 'q-new'),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(priceShown(), isTrue);
    await tapConfirm(tester);
    expect(result, isNotNull);
    expect(result!.fareQuoteId, 'q-new');
    expect(result!.fareTotalKr, 245);
    await close(tester);
  });

  testWidgets('a tap after the 4 s continues', (tester) async {
    await open(tester);
    await movePinNorth(tester, 400);
    answer.complete(
      const SetPickupFare(totalKr: 245, currency: 'SEK', quoteId: 'q-new'),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(priceShown(), isFalse);
    await tapConfirm(tester);
    expect(result!.fareQuoteId, 'q-new');
    await close(tester);
  });

  testWidgets('a tap in the normal state continues', (tester) async {
    await open(tester);
    await tapConfirm(tester);
    expect(result!.fareQuoteId, 'q-first');
    expect(result!.fareTotalKr, 231);
    await close(tester);
  });

  testWidgets('"Calculating" in Swedish and French', (tester) async {
    for (final (lang, word) in [('sv', 'Beräknar'), ('fr', 'Calcul')]) {
      L10n.use(lang);
      await open(tester);
      await movePinNorth(tester, 400);
      expect(label(tester), word);
      answer.complete(null);
      await tester.pump();
      await close(tester);
    }
    L10n.use('en');
  });

  testWidgets('layers: a tap shows the satellite map (labels kept), a '
      'second tap the normal map; the choice stays while the screen is open', (
    tester,
  ) async {
    await open(tester);
    MapType type() =>
        tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap)).mapType;
    final layers = find.byKey(const ValueKey('set-pickup-layers'));
    expect(layers, findsOneWidget);
    expect(type(), MapType.normal);
    await tester.tap(layers);
    await tester.pump();
    expect(type(), MapType.hybrid);
    await movePinNorth(tester, 100);
    await tester.pump(const Duration(seconds: 1));
    expect(type(), MapType.hybrid, reason: 'kept while the screen is open');
    await tester.tap(layers);
    await tester.pump();
    expect(type(), MapType.normal);
    await close(tester);
  });
}
