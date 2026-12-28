// The owner's five cancel screens (approved 2026-12-23,
// cancel-ride/cancel-situations.png), in en, sv and fr, and the small phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';
import 'cancel_look_harness.dart';

void main() {
  setUpAll(loadRealFonts);

  void picture(
    String name, {
    String lang = 'en',
    Size size = const Size(402, 874),
    double text = 1,
    CancelPhase? after,
    String? pick,
    bool fee = false,
  }) => testWidgets('picture $name', (t) async {
    L10n.use(lang);
    final shot = GlobalKey();
    await openCancelLook(
      t,
      lang: lang,
      size: size,
      dpr: 2,
      text: text,
      after: after,
      feeNote: fee ? L10n.current.cancelCostsNow('45,00 kr') : null,
      shot: shot,
    );
    if (pick != null) {
      await t.tap(cancelTile(pick));
      for (var i = 0; i < 14; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('goldens/cancel_look_$name.png'),
    );
  });

  for (final lang in ['en', 'sv', 'fr']) {
    picture('searching_$lang', lang: lang);
    picture(
      'on_the_way_$lang',
      lang: lang,
      after: CancelPhase.matched,
      fee: true,
    );
    picture(
      'on_the_way_wrong_pickup_$lang',
      lang: lang,
      after: CancelPhase.matched,
      pick: 'pickup_incorrect',
    );
    picture('in_trip_$lang', lang: lang, after: CancelPhase.inTrip);
    picture('booked_$lang', lang: lang, after: CancelPhase.reservation);
  }
  picture('searching_wrong_address_en', pick: 'destination_change');
  picture('searching_en_320', size: const Size(320, 568));
  picture('searching_en_320_text2', size: const Size(320, 568), text: 2);
}
