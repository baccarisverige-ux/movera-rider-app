// Owner 2026-12-12 (picked mockup Option A, the clean list): the confirm
// sheet after choosing a category. Sheet down: the chosen category's car,
// name, blue seats and price, the pickup row, and Confirm with the price.
// Sheet up adds the pickup spots, bags (No / 1–2 / 3+) and Pay in car with
// the owner's receipt-and-card icon.
//
// Screenshots of the live screen (sheet up and down, Movera and XL) are
// opt-in (the screen's Poppins is not bundled):
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/pickup/confirm_sheet_a_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/payments/presentation/pay_in_car_icon.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

/// A calm map stand-in (map tiles do not draw in a test).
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

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _pumpSheet(
  WidgetTester tester, {
  String id = 'movera',
  String name = 'Movera',
  int seats = 4,
  double total = 226,
  double discount = 0,
  String brand = 'cash',
  bool open = false,
  bool screenshot = false,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // No map platform view in a test (as Home's tests).
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  CustomGoogleMap.debugStandIn = (_) =>
      const CustomPaint(painter: _MapStandIn(), child: SizedBox.expand());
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
        fare: SetPickupFare(totalKr: total, discountKr: discount),
        payment: SetPickupPayment(
          brand: brand,
          name: brand == 'cash' ? 'Cash' : 'Visa',
          detail: brand == 'cash' ? '' : '•••• 4242',
        ),
        brandMark: (_) => const Icon(Icons.credit_card_rounded),
        onChangePayment: () async => null,
        showChangeCategory: true,
        geocoding: _SilentGeocoder(),
        airports: _noAirports,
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
  if (screenshot) {
    await precacheShownImages(tester);
    // The pickup spots (Main entrance, …) come in after the address.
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

bool _shown(WidgetTester tester, Finder finder) {
  if (finder.evaluate().isEmpty) return false;
  final opacity = tester.widgetList<FadeTransition>(
    find.ancestor(of: finder, matching: find.byType(FadeTransition)),
  );
  return opacity.every((f) => f.opacity.value > 0.5);
}

/// Not an airport test: Set pickup's airport check gets no airports (the
/// app's own list would call the real server from the test).
final _noAirports = AirportRepository(get: (_) async => {'items': []});

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  setUp(() => L10n.use('en'));

  test('Option A is on; the old sheet stays behind the flag (Rule 21)', () {
    expect(SetPickupPage.optionA, isTrue);
  });

  testWidgets('sheet down: the chosen car, name and grey seats only (no '
      'times, no price), the pickup row, and "Confirm and pay" centred with '
      'no price (owner 2026-12-12)', (tester) async {
    // Owner 2026-12-23: the car row is only left at an airport.
    SetPickupPage.spotLook = false;
    addTearDown(() => SetPickupPage.spotLook = true);
    await _pumpSheet(tester, id: 'xl', name: 'XL', seats: 6, total: 312);
    final picture = tester.widget<RidePicture>(
      find.byKey(const ValueKey('set-pickup-ride-picture')),
    );
    expect(picture.rideId, 'xl');
    expect(
      RidePicture.v38AssetFor(picture.rideId, picture.imageKey),
      'assets/images/rides/v38/car_xl.webp',
    );
    // D-6 (picture Bs, owner 2026-12-16): the seats are grey text.
    final seats = tester.widget<Text>(
      find.byKey(const ValueKey('set-pickup-seats')),
    );
    expect(seats.data, '6 seats');
    expect(seats.style!.color, const Color(0xFF6E6E73));
    expect(find.byKey(const ValueKey('set-pickup-price')), findsNothing);
    expect(find.textContaining('312'), findsNothing, reason: 'no price');
    expect(find.textContaining('Driver arrives'), findsNothing);
    expect(find.textContaining('Arrive'), findsNothing);
    expect(find.text('Drottninggatan 1'), findsOneWidget);
    final label = tester.widget<Text>(
      find.byKey(const ValueKey('set-pickup-confirm-label')),
    );
    expect(label.data, 'Confirm and pay');
    expect(label.textAlign, TextAlign.center);
    expect(
      find.byKey(const ValueKey('set-pickup-confirm-price')),
      findsNothing,
    );
    expect(find.text('Confirm XL'), findsNothing);
    // Down: no bags, no payment.
    expect(
      _shown(tester, find.byKey(const ValueKey('set-pickup-bags-row'))),
      isFalse,
    );
    expect(
      _shown(tester, find.byKey(const ValueKey('set-pickup-pay-row'))),
      isFalse,
    );
    // The old sheet's pieces are not drawn.
    expect(find.text('Confirm and search'), findsNothing);
    expect(find.byKey(const ValueKey('set-pickup-bags-chip')), findsNothing);
    await _close(tester);
  });

  testWidgets('sheet up: bags No / 1–2 / 3+ (a tap chooses), Pay in car '
      'with the green cash note and "⌄" (D-6, picture Bs)', (tester) async {
    // Owner 2026-12-23 (decision 237): this row is only left at an
    // airport; elsewhere set_pickup_spot_rows_test.dart.
    SetPickupPage.spotLook = false;
    addTearDown(() => SetPickupPage.spotLook = true);
    await _pumpSheet(tester, open: true);
    expect(
      _shown(tester, find.byKey(const ValueKey('set-pickup-bags-row'))),
      isTrue,
    );
    expect(find.text('No'), findsOneWidget);
    expect(find.text('1–2'), findsOneWidget);
    expect(find.text('3+'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-pickup-bags-2')));
    await _frames(tester, 20);
    final chosen = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byKey(const ValueKey('set-pickup-bags-2')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final pill = chosen.decoration! as BoxDecoration;
    expect(pill.color, Colors.white);
    // D-6 (picture Bs): the chosen pill has an ink outline.
    expect((pill.border! as Border).top.color, const Color(0xFF111111));
    // D-6 (picture Bs): the green cash note, "⌄", no chevron.
    final icon = tester.widget<PayInCarIcon>(
      find.byKey(const ValueKey('set-pickup-pay-in-car')),
    );
    expect(icon.size, 30);
    expect(find.text('Pay in car'), findsOneWidget);
    expect(find.text('Cash or card to the driver'), findsOneWidget);
    expect(find.byKey(const ValueKey('set-pickup-pay-more')), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    await _close(tester);
  });

  testWidgets('a discount: no price on the sheet, the promotion is named on '
      'the pay row', (tester) async {
    await _pumpSheet(tester, total: 200, discount: 26, open: true);
    expect(find.byKey(const ValueKey('set-pickup-price-before')), findsNothing);
    expect(find.textContaining('200'), findsNothing);
    final promotion = find.byKey(const ValueKey('set-pickup-promotion'));
    expect(promotion, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('set-pickup-pay-row')),
        matching: promotion,
      ),
      findsOneWidget,
    );
    await _close(tester);
  });

  testWidgets('a card shows its own mark and its detail line', (tester) async {
    // Owner 2026-12-23 (decision 237): this row is only left at an
    // airport; elsewhere set_pickup_spot_rows_test.dart.
    SetPickupPage.spotLook = false;
    addTearDown(() => SetPickupPage.spotLook = true);
    await _pumpSheet(tester, brand: 'cards', open: true);
    expect(find.byKey(const ValueKey('set-pickup-pay-in-car')), findsNothing);
    expect(find.byIcon(Icons.credit_card_rounded), findsOneWidget);
    expect(find.text('•••• 4242'), findsOneWidget);
    await _close(tester);
  });

  for (final language in ['sv', 'fr']) {
    testWidgets('Confirm in $language', (tester) async {
      L10n.use(language);
      await _pumpSheet(tester);
      expect(
        find.text(
          language == 'sv' ? 'Bekräfta och betala' : 'Confirmer et payer',
        ),
        findsOneWidget,
      );
      await _close(tester);
      L10n.use('en');
    });
  }

  // ---- Screenshots of the live screen (opt-in) ----
  const rides = <(String, String, int, double)>[
    ('movera', 'Movera', 4, 226),
    ('xl', 'XL', 6, 312),
  ];
  for (final (id, name, seats, total) in rides) {
    for (final open in [true, false]) {
      final state = open ? 'up' : 'down';
      testWidgets(
        'confirm sheet A: $name, sheet $state',
        skip: _poppins == null,
        (tester) async {
          debugDisableShadows = false;
          await _pumpSheet(
            tester,
            id: id,
            name: name,
            seats: seats,
            total: total,
            open: open,
            screenshot: true,
          );
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(SetPickupPage),
            matchesGoldenFile(
              'goldens/confirm_sheet_a_${id}_${state}_402x874.png',
            ),
          );
          await _close(tester);
          debugDisableShadows = true;
        },
      );
    }
  }
}
