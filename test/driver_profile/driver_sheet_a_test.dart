import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/driver_profile/application/driver_profile_data.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_profile_sheet.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Design A (owner 2026-11-29 chose "A"; Rules
/// plan/screens-2026-11-29/driver-min-profil/mockup/A-preview-sheet.png):
/// the rider's driver sheet is the same as the driver's "View as rider":
/// black verified badge, no gradient or gold ring, globe and pin pills,
/// one bordered stats card, Solar compliment pills with counts.
const _json = {
  'driverId': 'drv_1',
  'firstName': 'Hassan',
  'verified': true,
  'photoUrl': null,
  'languages': ['sv', 'en', 'ar'],
  'city': 'Stockholm län',
  'sinceMonth': '2026-11',
  'years': 0,
  'tripCount': 25,
  'rating': null,
  'compliments': [
    {'code': 'good_music', 'count': 1},
  ],
  'milestones': <Object>[],
};

const _driver = MatchedDriver(
  id: 'drv_1',
  firstName: 'Hassan',
  rating: 0,
  tripCount: 25,
  vehicleMake: 'Toyota',
  vehicleModel: 'Corolla',
  vehicleColor: 'Vit',
  plate: 'ABC 123',
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => L10n.use('en'));

  testWidgets('rider sheet: design A layout, black badge, Solar icons', (
    tester,
  ) async {
    L10n.use('sv');
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          locale: const Locale('sv'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: DriverProfileSheet(
                profile: DriverPublicProfile.fromJson(_json),
                driver: _driver,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Black verified badge, not the old blue Material icon.
    expect(find.byKey(const ValueKey('solar-verified')), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsNothing);
    // No gradient, no gold ring.
    final boxes = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>();
    expect(boxes.where((d) => d.gradient != null), isEmpty);
    expect(boxes.where((d) => d.color == dpGold), isEmpty);
    // Globe and pin pills, in this order, above the stats card.
    final globe = find.byKey(const ValueKey('solar-globe'));
    final pin = find.byKey(const ValueKey('solar-pin'));
    final stats = find.byKey(const ValueKey('dp-stats-card'));
    expect(globe, findsOneWidget);
    expect(pin, findsOneWidget);
    expect(tester.getCenter(pin).dy, greaterThan(tester.getCenter(globe).dy));
    expect(tester.getRect(stats).top, greaterThan(tester.getRect(pin).bottom));
    final card = tester.widget<Container>(stats);
    final deco = card.decoration! as BoxDecoration;
    // The approved look of 2026-12-24: a grey card, no line around it.
    expect(deco.color, RiderLook.card);
    expect(deco.borderRadius, BorderRadius.circular(22));
    // The Solar compliment pill: black disc, white icon, count.
    final chip = find.byKey(const ValueKey('dp-compliment-good_music'));
    expect(
      find.descendant(
        of: chip,
        matching: find.byKey(const ValueKey('solar-music')),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: chip, matching: find.text('1')), findsOne);
    expect(
      find.descendant(of: chip, matching: find.byType(Icon)),
      findsNothing,
    );
    // The rider's own photo logic stays (DriverPhotoAvatar under dp-photo).
    expect(find.byKey(const ValueKey('dp-photo')), findsOneWidget);
    expect(find.text('Movera-förare sedan november 2026'), findsOneWidget);
  });
}
