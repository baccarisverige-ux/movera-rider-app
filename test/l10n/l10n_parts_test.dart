import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

// Base split (owner 2026-11-05, rule 25): the rider texts live in one file
// per area, lib/l10n/parts/<area>.<lang>.arb, and tool/l10n_parts.py
// combines them into the one ARB per language that gen-l10n reads.

const _langs = ['en', 'fr', 'sv'];

List<String> _areas() =>
    Directory('lib/l10n/parts')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((name) => name.endsWith('.arb'))
        .map((name) => name.split('.').first)
        .toSet()
        .toList()
      ..sort();

/// What tool/l10n_parts.py writes: the inner lines of every area file,
/// areas in name order.
String _merged(String lang) {
  final bodies = <String>[];
  for (final area in _areas()) {
    final lines = File(
      'lib/l10n/parts/$area.$lang.arb',
    ).readAsStringSync().trimRight().split('\n');
    if (lines.length > 2) {
      bodies.add(lines.sublist(1, lines.length - 1).join('\n'));
    }
  }
  return '{\n${bodies.join(',\n')}\n}\n';
}

/// Every key and value, key order ignored.
String _canonical(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${_canonical(value[k])}').join(',')}}';
  }
  if (value is List) return '[${value.map(_canonical).join(',')}]';
  return jsonEncode(value);
}

void main() {
  test('each ARB is exactly its area files combined', () {
    for (final lang in _langs) {
      expect(
        File('lib/l10n/app_$lang.arb').readAsStringSync(),
        _merged(lang),
        reason: 'Run python3 tool/gen_l10n_messages.py and commit the result.',
      );
    }
  });

  test('each area holds the same messages in every language, once', () {
    final seen = <String, String>{};
    for (final area in _areas()) {
      Set<String> keys(String lang) =>
          (jsonDecode(File('lib/l10n/parts/$area.$lang.arb').readAsStringSync())
                  as Map<String, dynamic>)
              .keys
              .where((k) => !k.startsWith('@'))
              .toSet();
      for (final lang in _langs) {
        expect(keys(lang), keys('en'), reason: '$area.$lang.arb');
      }
      for (final key in keys('en')) {
        expect(seen[key], isNull, reason: '$key is in ${seen[key]} and $area');
        seen[key] = area;
      }
    }
  });

  test('the split kept every key and value of the ARBs before it', () {
    // sha256 of each ARB's keys and values (key order ignored), taken from
    // the single-file ARBs before the split (base/split-rider-big-3). A later
    // PR that changes a text updates these to the values the failure prints.
    // v0.18.93 (job C9): + waitingPausedDriverAway (autoArrive.texts.riderPaused).
    // BQ-V46 (G7): menuAppVersion drops the "v" ("Movera Rider 1.4.0 (583)").
    // BQ-V41 (wallet history): + 14 texts in the wallet_history area.
    // BQ-V39: + 21 refund choice texts (payments area, contract debtModel.refunds).
    // v0.18.108 (job C9b): + stopWaitingPausedDriverAway
    // (autoArrive.stops.texts.riderStopPaused).
    // BQ-V16: + historyPlannedRoute (past ride on the server's planned route).
    // J10 (debt model): + quoteDebtLine, riderDebtAboveMax, walletFee,
    // walletDebtPaid, walletYouOwe (payments area, contract debtModel.texts).
    // Saved-places design (contract v0.18.129): + 7 places* texts.
    // R4 (2026-11-20): + pinDecidedByArea, pinStatusByArea (ride area).
    // Real SMS sign-in codes (contract v0.18.133 smsSignIn.texts):
    // + errSmsNotSent, errSmsDailyLimit; textFourDigitCode 4 -> 6 (owner
    // 2026-11-20 "Yes, 4 → 6 only (Rec.)").
    // Account deletion E1 (contract v0.18.134): + deleteOpenTrip, accountClosed (account area).
    // v0.18.136 (Stripe rider fee): + 5 fee* card-payment texts.
    // v0.18.143 (change route while searching): + priceChangedTitle,
    // confirmNewPrice (general area).
    // v0.18.144 (live location + adjust-pickup banner): + 7 live* texts
    // (live_location area).
    // v0.18.148 (sosPressTime): + sosNotSent (safety area, owner to confirm).
    // Admin sign-out (contract v0.18.149): + signedOutByMovera (account area).
    // P16c (contract v0.18.154 appUpdate.texts): + minVersionTitle,
    // minVersionBody, minVersionUpdate (app_update area).
    // v0.18.155 driver profile: + 27 texts in the driver_profile area.
    // Owner 2026-11-23: + dpChat (short chat button word, driver_profile).
    // Owner 2026-11-23 (approved search screen): + 8 fd* texts in the
    // searching_screen area (Justera, edit subtitle, share-location sheet).
    // Owner 2026-11-23 (raise card R2): + bumpSubtitle, bumpSliderHint.
    // Owner 2026-11-23 (games): + the games area (quiz and puzzle texts).
    // Owner 2026-11-23 (screen 2): + dpFromDriver (inline driver message).
    // Share my trip (2026-11-27): + 10 shareTrip* texts (safety area).
    // Owner 2026-11-27 (saved places v4): + spQuickTagline,
    // spFavoritesHeader, spOtherPlacesHeader, spSavePlace (saved_places).
    // v0.18.174 (owner v8 price popup): + priceRecalculatedTitle,
    // priceUpdatedRecalculated, bookCategoryForPrice, priceUpdatedClose.
    // v0.18.175 (pinPerZone, owner OK 2026-11-28): + pinAlwaysTitle,
    // pinAlwaysHelp, pinAreaAlways (safety area).
    // v0.18.186 (cancel screens + upgrade): + 37 sc* texts (searching_cancel).
    // Owner 2026-11-30 (adjust pickup on the cancel sheets): + adjustPickupInstead.
    // v0.18.192 (searching sheet v2 + other sheets): + 22 texts (searching_sheet area).
    // v0.18.195 (job 0.18.189 Face ID sign-in): + 19 bio* texts (biometric area),
    // incl. the Face ID block and the choice screen (owner 2026-12-02);
    // + 6 (ask again, Klart!, Loggar in…, Avbryt, the error line; owner 2026-12-02);
    // + 4 (Fable round 3: switch failed, locked, unavailable, enable reason);
    // + bioScanFailed (Fable round 4).
    // Owner 2026-12-03 (job-faster-pickup-text): searchRaiseBid text changed (fr shortened).
    // v0.18.200 (busy category): + busyCategoryPill (ride area).
    // Owner 2026-12-04 (job-rider-glass-tabbar): + navScheduleTab (one-word tab label).
    // Owner 2026-12-03 (Movera Race, one game in the card): + the drive_games
    // area (raceName, raceClose and 6 driveGame* texts); - the 7 parkGame*
    // texts of the old Movera Park game (deleted, owner asked).
    // v0.18.205 guest booking (owner 2026-12-06, mockup v8): + the
    // guest_booking area (11 texts); #759 round 2: + chooseOnMapBar (search).
    // RIDER-CHOOSE-RIDE-V38 (Fable): + rideTimeFinding, rideSeatsSpoken.
    // ACTIVITY-TAB (owner 2026-12-08): + navActivityTab (+ @navScheduleTab
    // note "unused since ACTIVITY-TAB, kept by Rule 21").
    // CHOOSE-RIDE-REDESIGN R-4 (job 1): + topBarPickupIn, topBarDropoffArriveIn,
    // topBarPickupAt, topBarPickup, topBarDropoff, rideRowArrivalAndMinutes,
    // payInCarSubline, rideProfilePersonal, rideProfileBusiness (ride area);
    // en dropoffAround "Dropoff" -> "Drop-off".
    // Exact-v2 mockup (owner after TestFlight 92): + rideMoreOptions (ride
    // area; en 2727 -> 2729 with its @ note, fr and sv 2020 -> 2021).
    // NEW-CATEGORIES (ASSETS-1): + ride_signs area (rideSignSeatLabel,
    // rideSignPawLabel, rideSignBoltLabel: spoken labels of the v39 car signs).
    // WALLET-R (owner 2026-12-09, pay-in-car wallet): + the wallet_pay_in_car
    // area (11 texts: balance switch, voucher code).
    // WALLET-HOOK-R: + payInCarWalletUsed (wallet_pay_in_car area).
    // Lane B job 1 (v0.18.209 Movera credit): + the movera_credit area
    // (receiptFullPrice, receiptMoveraDiscount, receiptPaidInCar,
    // receiptMoveraNote).
    // COMBINED-TEST: all of the above merged + 3 ride sign labels
    // (wheelchair, parcel, van) + WALLET-R rideProfileUpper/SharedNote:
    // en 2777, fr and sv 2045.
    // area (14 texts: balance switch, voucher code, ride profile).
    const before = {
      'en': (
        '9c2672de66e7bf50ff0966389ac4a06cf4654be9d96fb8ba8487380d6728f3f3',
        2777,
      ),
      'fr': (
        'ce9a0f19039d8f88e8485a2f6aad1256a0d5a9d4a89417df9fad8469864c5681',
        2045,
      ),
      'sv': (
        '80ddda750f85efb2381afea0bf153bee836b0754617ec4285c8b1fd854c73abd',
        2045,
      ),
    };
    for (final lang in _langs) {
      final arb =
          jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync())
              as Map<String, dynamic>;
      final hash = sha256.convert(utf8.encode(_canonical(arb))).toString();
      expect(arb.length, before[lang]!.$2, reason: lang);
      expect(hash, before[lang]!.$1, reason: '$lang now: $hash');
    }
  });
}
