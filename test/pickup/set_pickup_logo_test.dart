// Plan job 18: the Google logo on Set pickup stands on the sheet, closed
// and open, and the map box never moves under the still pin.
// Payment screens D-6 (owner picture Bs, mockups/payments-2026-12-15,
// owner 2026-12-16): the compact Set location sheet. "4 seats" in grey,
// "Change" underlined, text-only spot chips (the chosen one outlined, "On
// map" kept last), the outlined bags pill, Pay in car with the green cash
// note, "⌄", "Cash or card to the driver" and the Personal / Business chip
// (only while the Business profile is switched on). Confirm and its price
// states stay as before (their own tests, unedited).
//
// The screenshots use the real fonts (test/ride_selection/real_fonts.dart),
// so CI renders them on every run (not opt-in).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_spot.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/real_fonts.dart';

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

class _MapStandIn extends CustomPainter {
  const _MapStandIn();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEEF),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    canvas
      ..drawLine(Offset(-20, h * 0.18), Offset(w + 20, h * 0.30), road)
      ..drawLine(Offset(w * 0.30, -20), Offset(w * 0.42, h), road)
      ..drawLine(Offset(-20, h * 0.46), Offset(w + 20, h * 0.40), road);
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

final _noAirports = AirportRepository(get: (_) async => {'items': []});

/// The address's pickup spots as the live app names them (the approximate
/// entrances and Parking), so the chips can be compared with picture Bs.
class _ThreeSpots extends PickupSpotsController {
  @override
  Future<List<PickupSpot>> forAddress({
    required LatLng at,
    required String address,
    LatLng? home,
  }) async {
    final l10n = L10n.current;
    PickupSpot spot(String id, String title, double northM) => PickupSpot(
      id: id,
      title: title,
      subtitle: '',
      kind: PickupSpotKind.entrance,
      position: LatLng(at.latitude + northM / 111320, at.longitude),
    );
    return [
      spot(
        'entrance-main',
        l10n.pickupSpotApproximate(l10n.pickupSpotMainEntrance),
        25,
      ),
      spot(
        'entrance-side',
        l10n.pickupSpotApproximate(l10n.pickupSpotSideEntrance),
        -25,
      ),
      spot('parking', l10n.pickupSpotParking, 40),
    ];
  }
}

/// The saved profile the chip reads (Business when true).
bool _business = false;

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(402, 874),
  double textScale = 1,
  TargetPlatform platform = TargetPlatform.iOS,
  String brand = 'cash',
  bool open = true,
  Future<SetPickupPayment?> Function()? onChangePayment,
  bool settleImages = false,
  bool spots = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = platform;
  CustomGoogleMap.debugStandIn = (_) =>
      const CustomPaint(painter: _MapStandIn(), child: SizedBox.expand());
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: SetPickupPage(
        initialPosition: const LatLng(59.1955, 17.6253),
        initialAddress: 'Klockarvägen 37, Södertälje',
        destinationAddress: 'Hovslagarvägen 5',
        destinationPosition: const LatLng(59.2000, 17.6300),
        ride: const SetPickupRide(
          rideId: 'movera',
          name: 'Movera',
          image: 'movera',
          seats: 4,
          etaMin: 5,
          tripMinutes: 12,
          pickupMinutes: 5,
        ),
        fare: SetPickupFare(totalKr: 231),
        payment: SetPickupPayment(
          brand: brand,
          name: brand == 'cash' ? 'Cash' : 'Visa',
          detail: brand == 'cash' ? '' : '•••• 4242',
        ),
        brandMark: (_) => const Icon(Icons.credit_card_rounded),
        onChangePayment: onChangePayment ?? () async => null,
        showChangeCategory: true,
        geocoding: _SilentGeocoder(),
        airports: _noAirports,
        spotsController: spots ? _ThreeSpots() : null,
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (open) {
    await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
    await _frames(tester, 40);
  }
  if (spots) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await _frames(tester, 10);
    // The rider chose "Main entrance" (picture Bs).
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-spot-entrance-main')),
    );
    await _frames(tester, 60);
  }
  if (settleImages) {
    await precacheShownImages(tester);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
  debugDefaultTargetPlatformOverride = null;
  CustomGoogleMap.debugStandIn = null;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    L10n.use('en');
    _business = false;
    RideProfileChip.enabled = () => true;
    RideProfileChip.loadBusiness = () async => _business;
  });
  tearDown(() {
    RideProfileChip.enabled = () => true;
  });

  for (final size in const [Size(390, 844), Size(402, 874), Size(320, 568)]) {
    testWidgets('the logo stands on the sheet: $size', (tester) async {
      await _pump(tester, open: false, size: size);
      final sheet = find.byKey(const ValueKey('set-pickup-sheet'));
      final map = find.byType(CustomGoogleMap);
      double gap() {
        final pad = tester.widget<CustomGoogleMap>(map).padding;
        expect(pad.top, pad.bottom);
        expect(tester.getRect(map), Offset.zero & size, reason: 'a still box');
        return tester.getRect(sheet).top -
            (tester.getRect(map).bottom - pad.bottom);
      }

      expect(gap(), closeTo(0, 1), reason: 'closed');
      await tester.drag(sheet, const Offset(0, -300));
      await _frames(tester, 40);
      final open = tester.getSize(sheet).height;
      // A small phone: the open sheet covers more than half. The map may not
      // move under the pin, so the logo stays as high as it can.
      final most = (size.height - 48) / 2;
      expect(gap(), closeTo(open > most ? most - open : 0, 1), reason: 'open');
      await tester.drag(sheet, const Offset(0, 300));
      await _frames(tester, 40);
      expect(gap(), closeTo(0, 1), reason: 'closed again');
      await _close(tester);
    });
  }
}
