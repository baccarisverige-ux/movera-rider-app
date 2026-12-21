// c4 Ride details (approved mock-up 2026-12-18): the sheet with the real
// fonts at 390 x 844, en and sv, to compare by eye with
// Rules/mockups/payments-2026-12-18/c4-ridedetails-en.png / -sv.png.
// Written to real_font/ride_details_c4/ with --update-goldens and compared
// otherwise.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';
import 'real_font_assets.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(serveTestFontAssets);

  const shot = ValueKey('ride-details-c4-shot');

  for (final lang in ['en', 'sv']) {
    testWidgets('real-font screenshot 390x844 ride details c4 $lang', (
      t,
    ) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      await t.pumpWidget(
        RepaintBoundary(
          key: shot,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              backgroundColor: const Color(0xFF8A8A8A),
              body: Align(
                alignment: Alignment.bottomCenter,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  child: RideDetailsSheet(
                    pickupAddress: 'Klockarvägen 37',
                    destinationAddress: 'Klockarvägen 37',
                    rideType: 'Movera',
                    price: 108,
                    paymentMethod: 'cash',
                    notes: RideNotes.empty,
                    onCancelTrip: () {},
                    onEditPickup: () {},
                    onEditDestination: () {},
                    onAddStop: () {},
                    onChangePayment: () {},
                    onFasterPickup: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile(
          'real_font/ride_details_c4/ride_details_c4_$lang.png',
        ),
      );
    });
  }
}
