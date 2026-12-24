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
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/payments/presentation/pay_in_car_icon.dart';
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
  // The sheet an airport pickup keeps (owner 2026-12-23): other places have
  // the new look, test/pickup/set_pickup_spot_look_test.dart.
  setUp(() => SetPickupPage.spotLook = false);
  tearDown(() => SetPickupPage.spotLook = true);
  setUp(() {
    L10n.use('en');
    _business = false;
    RideProfileChip.enabled = () => true;
    RideProfileChip.loadBusiness = () async => _business;
  });
  tearDown(() {
    RideProfileChip.enabled = () => true;
  });

  testWidgets('ride row: car, name and "4 seats" in grey text', (tester) async {
    await _pump(tester, open: false);
    final seats = tester.widget<Text>(
      find.byKey(const ValueKey('set-pickup-seats')),
    );
    expect(seats.data, '4 seats');
    expect(seats.style!.color, RiderLook.muted);
    expect(find.byKey(const ValueKey('set-pickup-seats-person')), findsNothing);
    await _close(tester);
  });

  testWidgets('pickup row: "Change" in ink, underlined', (tester) async {
    await _pump(tester);
    final change = tester.widget<Text>(
      find.byKey(const ValueKey('set-pickup-change')),
    );
    expect(change.data, 'Change');
    expect(change.style!.decoration, TextDecoration.underline);
    expect(change.style!.color, RiderLook.ink);
    await _close(tester);
  });

  testWidgets('spot chips: text only; "On map" stays the last chip', (
    tester,
  ) async {
    await _pump(tester, settleImages: true);
    final spots = find.byKey(const ValueKey('set-pickup-spots'));
    expect(spots, findsOneWidget);
    // No icon per spot kind; only "On map" keeps its "+".
    for (final icon in [
      Icons.door_front_door_rounded,
      Icons.local_parking_rounded,
      Icons.history_rounded,
      Icons.home_rounded,
    ]) {
      expect(
        find.descendant(of: spots, matching: find.byIcon(icon)),
        findsNothing,
      );
    }
    expect(
      find.descendant(of: spots, matching: find.text('On map')),
      findsOneWidget,
    );
    await _close(tester);
  });

  testWidgets('bags: the chosen pill is outlined in blue; 44 pt targets', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('set-pickup-bags-1')));
    await _frames(tester, 20);
    final pill =
        tester
                .widget<AnimatedContainer>(
                  find.descendant(
                    of: find.byKey(const ValueKey('set-pickup-bags-1')),
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect((pill.border! as Border).top.color, RiderLook.blue);
    expect(pill.boxShadow, isNull);
    expect(
      tester.getSize(find.byKey(const ValueKey('set-pickup-bags-1'))).height,
      44,
    );
    await _close(tester);
  });

  testWidgets('pay row: green cash note, "Pay in car ⌄", "Cash or card to '
      'the driver", no chevron, Personal chip', (tester) async {
    await _pump(tester);
    expect(find.byType(PayInCarIcon), findsOneWidget);
    expect(find.text('Pay in car'), findsOneWidget);
    expect(find.text('Cash or card to the driver'), findsOneWidget);
    expect(find.byKey(const ValueKey('set-pickup-pay-more')), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    expect(
      find.byKey(const ValueKey('ride-profile-chip-personal')),
      findsOneWidget,
    );
    expect(find.text('Personal'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a card keeps its mark and detail line (no cash line)', (
    tester,
  ) async {
    await _pump(tester, brand: 'cards');
    expect(find.byType(PayInCarIcon), findsNothing);
    expect(find.text('•••• 4242'), findsOneWidget);
    expect(find.text('Cash or card to the driver'), findsNothing);
    await _close(tester);
  });

  testWidgets('Business: the chip is as Personal, with the black briefcase', (
    tester,
  ) async {
    _business = true;
    await _pump(tester);
    final chip = find.byKey(const ValueKey('ride-profile-chip-business'));
    expect(chip, findsOneWidget);
    final material = tester.widget<Material>(chip);
    expect(material.color, RiderLook.softButton);
    // Owner 2026-12-24 (business-luxury.png): a pill without a line, black
    // words, its own drawing.
    expect(
      tester
          .widget<RiderStickerIcon>(
            find.descendant(of: chip, matching: find.byType(RiderStickerIcon)),
          )
          .sticker,
      RiderSticker.business,
    );
    expect(material.shape, const StadiumBorder());
    expect(
      tester.widget<Text>(find.text('Business')).style!.color,
      RiderLook.ink,
    );
    expect(find.text('Business'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Business profile switched off: no chip', (tester) async {
    RideProfileChip.enabled = () => false;
    await _pump(tester);
    expect(find.byType(RideProfileChip), findsNothing);
    expect(find.text('Personal'), findsNothing);
    await _close(tester);
  });

  for (final key in ['set-pickup-pay-row', 'set-pickup-profile-chip']) {
    testWidgets('a tap on $key opens the payment page; back, the chip reads '
        'the profile again', (tester) async {
      var opened = 0;
      await _pump(
        tester,
        onChangePayment: () async {
          opened++;
          // The rider switched to Business on the payment page.
          _business = true;
          return null;
        },
      );
      expect(
        find.byKey(const ValueKey('ride-profile-chip-personal')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(ValueKey(key)));
      await _frames(tester, 10);
      expect(opened, 1);
      expect(
        find.byKey(const ValueKey('ride-profile-chip-business')),
        findsOneWidget,
      );
      await _close(tester);
    });
  }

  testWidgets('the sheet still drags open and closed', (tester) async {
    await _pump(tester, open: false);
    final sheet = find.byKey(const ValueKey('set-pickup-sheet'));
    final closedHeight = tester.getSize(sheet).height;
    await tester.drag(sheet, const Offset(0, -300));
    await _frames(tester, 40);
    final openHeight = tester.getSize(sheet).height;
    expect(openHeight, greaterThan(closedHeight));
    await tester.drag(sheet, const Offset(0, 300));
    await _frames(tester, 40);
    expect(tester.getSize(sheet).height, lessThan(openHeight));
    await _close(tester);
  });

  for (final language in ['en', 'sv', 'fr']) {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('320 pt wide, text x1.3, $language, ${platform.name}, '
          'Business chip shown: nothing overflows', (tester) async {
        L10n.use(language);
        _business = true;
        await _pump(
          tester,
          size: const Size(320, 640),
          textScale: 1.3,
          platform: platform,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(RideProfileChip), findsOneWidget);
        // A narrow phone: the chip is icon + arrow, the name stays whole.
        expect(find.text('Business'), findsNothing);
        final title = tester.renderObject<RenderParagraph>(
          find.text(L10n.current.payCash),
        );
        expect(title.didExceedMaxLines, isFalse);
        await _close(tester);
      });
    }
  }

  // The chip shows its word from 360 pt wide (also at text x1.3); below,
  // icon + arrow only so the method's name is never cut.
  for (final (width, scale, word) in [
    (359.0, 1.0, false),
    (360.0, 1.0, true),
    (360.0, 1.3, true),
    (402.0, 1.3, true),
  ]) {
    testWidgets(
      '$width pt, text x$scale: chip word ${word ? 'shown' : 'hidden'}, '
      'method name whole',
      (tester) async {
        _business = true;
        await _pump(tester, size: Size(width, 760), textScale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Business'), word ? findsOneWidget : findsNothing);
        final title = tester.renderObject<RenderParagraph>(
          find.text(L10n.current.payCash),
        );
        expect(title.didExceedMaxLines, isFalse);
        await _close(tester);
      },
    );
  }

  // Picture Bs with its entrance chips: Main entrance chosen (outlined),
  // the others grey, "On map" last; sheet up.
  for (final (name, platform, size) in [
    ('iphone', TargetPlatform.iOS, const Size(402, 874)),
    ('android', TargetPlatform.android, const Size(412, 915)),
  ]) {
    testWidgets('golden: Set location Bs with entrance chips, $name', (
      tester,
    ) async {
      debugDisableShadows = false;
      await _pump(
        tester,
        size: size,
        platform: platform,
        spots: true,
        settleImages: true,
      );
      expect(tester.takeException(), isNull);
      final chosen = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(const ValueKey('set-pickup-spot-entrance-main')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(chosen.color, Colors.white);
      expect(
        (chosen.shape! as RoundedRectangleBorder).side.color,
        RiderLook.blue,
      );
      await expectLater(
        find.byType(SetPickupPage),
        matchesGoldenFile('goldens/set_location_bs_${name}_spots_up.png'),
      );
      await _close(tester);
      debugDisableShadows = true;
    });
  }

  testWidgets('golden: 320 pt wide, text x1.3, en, Business chip, sheet up', (
    tester,
  ) async {
    debugDisableShadows = false;
    _business = true;
    await _pump(
      tester,
      size: const Size(320, 640),
      textScale: 1.3,
      spots: true,
      settleImages: true,
    );
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(SetPickupPage),
      matchesGoldenFile('goldens/set_location_bs_320_x1.3_en_up.png'),
    );
    await _close(tester);
    debugDisableShadows = true;
  });

  // Screenshots beside picture Bs (iPhone 402 x 874, Android 412 x 915).
  for (final (name, platform, size) in [
    ('iphone', TargetPlatform.iOS, const Size(402, 874)),
    ('android', TargetPlatform.android, const Size(412, 915)),
  ]) {
    for (final business in [false, true]) {
      for (final open in [true, false]) {
        final profile = business ? 'business' : 'personal';
        final state = open ? 'up' : 'down';
        testWidgets('golden: Set location Bs, $name, $profile, sheet $state', (
          tester,
        ) async {
          debugDisableShadows = false;
          _business = business;
          await _pump(
            tester,
            size: size,
            platform: platform,
            open: open,
            settleImages: true,
          );
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(SetPickupPage),
            matchesGoldenFile(
              'goldens/set_location_bs_${name}_${profile}_$state.png',
            ),
          );
          await _close(tester);
          debugDisableShadows = true;
        });
      }
    }
  }
}
