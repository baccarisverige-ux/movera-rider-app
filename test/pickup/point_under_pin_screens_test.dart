// The one rule on the other screens where a still pin picks a point: the
// saved point is the ground under the pin as it is drawn. Measured on the
// real screen, in metres, on three phones, two zooms and after a pan.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_spot.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

class _Geo extends AppGeocoding {
  final asked = <GeoPoint>[];
  @override
  Future<String?> reverse(GeoPoint point) async {
    asked.add(point);
    return 'Sveavägen 46';
  }
}

class _Store implements PreviousPickupsStore {
  @override
  Future<List<PreviousPickup>> read() async => const [];
  @override
  Future<void> write(List<PreviousPickup> pickups) async {}
}

/// The ground at [tip] on a flat, north-up map box showing [target] in its
/// middle (Web Mercator, exact).
GeoPoint _ground(Rect map, Offset tip, LatLng target, double zoom) {
  final world = 256 * math.pow(2, zoom);
  final r = target.latitude * math.pi / 180;
  final y =
      (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 +
      (tip.dy - map.center.dy) / world;
  final n = math.pi * (1 - 2 * y);
  return GeoPoint(
    math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi,
    target.longitude + (tip.dx - map.center.dx) / world * 360,
  );
}

double _metres(GeoPoint a, LatLng b) =>
    GeoDistance.metersBetween(a.latitude, a.longitude, b.latitude, b.longitude);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  void size(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> pan(WidgetTester t, LatLng to, double zoom) async {
    final map = t.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
    map.onCameraMoveStarted?.call();
    map.onCameraMove!(CameraPosition(target: to, zoom: zoom));
    map.onCameraIdle!();
    await frames(t, 20);
  }

  const first = LatLng(59.3300, 18.0700);
  const second = LatLng(59.3295, 18.0690);

  for (final phone in const [Size(320, 568), Size(390, 844), Size(402, 874)]) {
    for (final zoom in [16.0, 17.5]) {
      final name = '${phone.width.round()}x${phone.height.round()} z$zoom';

      testWidgets('Confirm spot (destination, stop, schedule, trip): $name', (
        t,
      ) async {
        size(t, phone);
        final geo = _Geo();
        ConfirmPickupResult? saved;
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  saved = await Navigator.of(context).push(
                    MaterialPageRoute<ConfirmPickupResult>(
                      builder: (_) => ConfirmPickupSpot(
                        initialPosition: const LatLng(59.3293, 18.0686),
                        initialAddress: 'Klockarvägen 37',
                        geocoding: geo,
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await frames(t, 12);
        await pan(t, first, zoom);
        await pan(t, second, zoom);
        final glyph = t.getRect(
          find.descendant(
            of: find.byKey(const ValueKey('pickup-pin')),
            matching: find.byIcon(Icons.location_on),
          ),
        );
        final under = _ground(
          t.getRect(find.byType(CustomGoogleMap)),
          Offset(glyph.center.dx, glyph.top + glyph.height * 22 / 24),
          second,
          zoom,
        );
        await t.tap(find.text('Confirm pickup').last);
        await frames(t, 8);
        expect(_metres(under, saved!.position), lessThan(3));
        final asked = geo.asked.last;
        expect(
          _metres(under, LatLng(asked.latitude, asked.longitude)),
          lessThan(3),
        );
      });

      testWidgets('Set pickup: $name', (t) async {
        size(t, phone);
        final geo = _Geo();
        SetPickupResult? saved;
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  saved = await SetPickupPage.open(
                    context,
                    initialPosition: const LatLng(59.3293, 18.0686),
                    initialAddress: 'Klockarvägen 37',
                    destinationAddress: 'Odenplan',
                    destinationPosition: const LatLng(59.3429, 18.0496),
                    ride: const SetPickupRide(
                      name: 'Comfort',
                      image: 'missing.png',
                      seats: 4,
                      etaMin: 6,
                      tripMinutes: 12,
                      pickupMinutes: 6,
                    ),
                    fare: const SetPickupFare(totalKr: 199),
                    payment: const SetPickupPayment(
                      brand: 'cash',
                      name: 'Cash',
                      detail: '',
                    ),
                    brandMark: (_) => const SizedBox(),
                    spotsController: PickupSpotsController(store: _Store()),
                    geocoding: geo,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await frames(t, 12);
        await pan(t, first, zoom);
        await pan(t, second, zoom);
        final pin = t.getRect(find.byKey(const ValueKey('set-pickup-pin')));
        final under = _ground(
          t.getRect(find.byType(CustomGoogleMap)),
          Offset(pin.center.dx, pin.top + pickupPinTipOffset),
          second,
          zoom,
        );
        final asked = geo.asked.last;
        expect(
          _metres(under, LatLng(asked.latitude, asked.longitude)),
          lessThan(3),
          reason: 'the address asked for',
        );
        await t.tap(find.byKey(const ValueKey('set-pickup-confirm')));
        await frames(t, 8);
        expect(_metres(under, saved!.position), lessThan(3));
      });
    }
  }
}
