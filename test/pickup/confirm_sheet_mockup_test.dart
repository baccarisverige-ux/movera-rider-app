// Owner 2026-12-12 (mockup before building): the rider's confirm sheet
// after choosing a category, before and after the redesign, at 402 x 874,
// for Movera and XL selected, drawn in the app's real fonts.
// Opt-in (the screen's Poppins is not bundled):
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/pickup/confirm_sheet_mockup_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

/// A calm map stand-in (map tiles do not draw in a test): the app's map
/// grey with a few white streets.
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
      ..drawLine(Offset(-20, h * 0.46), Offset(w + 20, h * 0.40), road)
      ..drawLine(
        Offset(w * 0.78, -20),
        Offset(w * 0.70, h),
        road..strokeWidth = 8,
      );
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

/// Select ride's "Pay in car" mark (select_ride_footer.dart `_brandMark`).
Widget _cashMark(String brand) => Container(
  width: 42,
  height: 38,
  padding: const EdgeInsets.all(7),
  decoration: BoxDecoration(
    color: const Color(0xFFEEF6F0),
    borderRadius: BorderRadius.circular(11),
    border: Border.all(color: const Color(0xFFE7EBEE)),
  ),
  child: const Icon(
    Icons.directions_car_filled_outlined,
    color: Color(0xFF1F7A4D),
    size: 20,
  ),
);

Future<void> _pumpSheet(
  WidgetTester tester, {
  required String id,
  required String name,
  required int seats,
  required int total,
  bool open = true,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SetPickupPage(
        initialPosition: const LatLng(59.3326, 18.0649),
        initialAddress: 'Drottninggatan 1',
        destinationAddress: 'Odenplan',
        destinationPosition: const LatLng(59.3429, 18.0496),
        ride: SetPickupRide(
          rideId: id,
          name: name,
          image: id,
          seats: seats,
          etaMin: 5,
          tripMinutes: 12,
          pickupMinutes: 5,
        ),
        fare: SetPickupFare(totalKr: total.toDouble()),
        payment: const SetPickupPayment(
          brand: 'cash',
          name: 'Cash',
          detail: '',
        ),
        brandMark: _cashMark,
        geocoding: _SilentGeocoder(),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (open) {
    await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
  try {
    await precacheShownImages(tester);
  } catch (_) {
    // Before: the catalog's image key is no asset (the grey car icon).
  }
  // The pickup spots (Main entrance, …) come in after the address.
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final String? _poppins = Platform.environment['POPPINS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', '400Regular'),
    ('Poppins_500', '500Medium'),
    ('Poppins_600', '600SemiBold'),
    ('Poppins_700', '700Bold'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins_$file.ttf')))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  tearDown(() {
    debugDisableShadows = true;
    SetPickupPage.redesign = false;
  });

  const rides = <(String, String, int, int)>[
    ('movera', 'Movera', 4, 226),
    ('xl', 'XL', 6, 312),
  ];

  for (final (id, name, seats, total) in rides) {
    // Before (sheet up); after with the sheet up and down.
    for (final (after, open) in [(false, true), (true, true), (true, false)]) {
      final look = after ? 'after_${open ? 'up' : 'down'}' : 'before';
      testWidgets(
        'confirm sheet mockup: $name selected, $look',
        skip: _poppins == null,
        (tester) async {
          debugDisableShadows = false;
          // No map platform view in a test (as Home's tests).
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          SetPickupPage.redesign = after;
          CustomGoogleMap.debugStandIn = (_) => const CustomPaint(
            painter: _MapStandIn(),
            child: SizedBox.expand(),
          );
          await _pumpSheet(
            tester,
            id: id,
            name: name,
            seats: seats,
            total: total,
            open: open,
          );
          // Before: the sheet loads the catalog's image key as an asset path,
          // which is no asset (the app shows the grey car icon instead).
          final error = tester.takeException();
          if (after) expect(error, isNull, reason: '$error');
          await expectLater(
            find.byType(SetPickupPage),
            matchesGoldenFile(
              'goldens/confirm_sheet_${id}_${look}_402x874.png',
            ),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDisableShadows = true;
          debugDefaultTargetPlatformOverride = null;
          CustomGoogleMap.debugStandIn = null;
        },
      );
    }
  }
}
