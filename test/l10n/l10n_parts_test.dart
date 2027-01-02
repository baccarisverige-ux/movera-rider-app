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
    // Owner 2026-12-10 (high top, sort chips): + rideSortRecommended,
    // rideSortDelivery, rideSortFastest (ride area; en 2729 -> 2735 with
    // their @ notes, fr and sv 2021 -> 2024).
    // RIDES-EXPAND mockup (owner 2026-12-10): + 13 rideHelp* (support area)
    // and rideCardGetHelp, rideCardExpand, rideCardCollapse (reservations
    // area); en 2735 -> 2767 with their @ notes, fr and sv 2024 -> 2040.
    // TRIP END (owner 2026-12-10): + rideCardFinishedAt (reservations
    // area; en 2767 -> 2769 with its @ note, fr and sv 2040 -> 2041).
    // Lane B job 1 (v0.18.209 Movera credit): + the movera_credit area
    // (receiptFullPrice, receiptMoveraDiscount, receiptPaidInCar,
    // receiptMoveraNote).
    // (Merged with main d70ecd5: en 2769 -> 2777, fr and sv 2041 -> 2045.)
    // Tax labels (contract 0.18.209 moveraCredit.labels, 2026-12-11): the
    // four texts became the contract's receiptFareInclVat ("Fare incl.
    // VAT"), receiptMoveraPromotion ("Movera promotion"),
    // receiptPaidToDriver ("Paid to driver") and receiptMoveraPromotionNote
    // (texts.ledgerLine); same counts.
    // Receipt number (contract 0.18.209 moveraCredit.receiptNumber, owner
    // 2026-12-11): receiptNumberLabel (+ its description in en): en 2777 ->
    // 2779, fr and sv 2045 -> 2046.
    // PROMOTIONS wire (0.18.213 Quote.appliedDiscount): + the promotions
    // area: ridePriceNowWas (the spoken new and old price of a ride row)
    // and promotionOfferEnded (409 discount_not_available at booking).
    // Rider integration 2026-12-12 (#780, #790, #776-#788, #786 on main
    // f8347b7): the merged texts; counts and hashes recomputed (en 2793).
    // CONFIRM SHEET A (owner 2026-12-12): + confirmSheetPickup (general
    // area; en 2793 -> 2795 with its @ note, fr and sv 2053 -> 2054).
    // 793-PRICE (review 2026-12-12/13): + confirmSheetPriceFailed and
    // confirmSheetShort (general area; en 2795 -> 2799 with their @ notes,
    // fr and sv 2054 -> 2056).
    // SET PICKUP BUTTON (owner 2026-12-14): + confirmSheetCalculating and
    // setPickupMapLayers; confirmSheetPickup is now "Confirm and pay"
    // (general area; en 2799 -> 2803 with their @ notes, fr and sv
    // 2056 -> 2058).
    // PROMOTION TAB (owner 2026-12-11): + promoTabName, promoTabLabel,
    // promoTabNone, promoTabComingSoon, promoTabRidesLeft (general area;
    // en 2769 -> 2779 with their @ notes, fr and sv 2041 -> 2046).
    // AIRPORT-TERMINAL (v0.18.224): + the airport area (airport screen,
    // Terminal | Airline, search, pop-up; en 2803 -> 2827 with their @
    // notes, fr and sv 2058 -> 2070).
    // Fable security C1 (contract 0.18.225
    // cardPayments.refundDestinationCardTexts): + refundToCard (payments
    // area; en 2793 -> 2795 with its @ note, fr and sv 2053 -> 2054).
    // (Merged with the airport release, main ed9f685: en 2827 -> 2829,
    // fr and sv 2070 -> 2071.)
    // Fable research M1 (contract 0.18.225 cardPayments.holdShownTexts and
    // errorTexts.card_hold_changed): + cardHoldShown, cardHoldChanged
    // (payments area; en 2829 -> 2833 with their @ notes, fr and sv
    // 2071 -> 2073).
    // P1b (contract 0.18.226 seller details / invoices): + the trip_details
    // area (17 keys: Details badge, rating box, receipt, invoice words; en
    // 2833 -> 2867 with their @ notes, fr and sv 2073 -> 2090).
    // Payment screens D-6 (picture Bs): + payInCarCashOrCard (payments
    // area; en 2867 -> 2869 with its @ note, fr and sv 2090 -> 2091).
    // Payment screens D-5 (business_receipts area, pictures 9a–9g): + 20
    // Receipts / work e-mail texts; D-6 (picture Bs): + payInCarCashOrCard;
    // D-2 (payment_screen area): + 8 Payment screen texts (on top of main's
    // trip_details: en 2869 -> 2925 with their @ notes, fr and sv 2091 ->
    // 2119).
    // P3 (contract 0.18.228 debtWallet.texts / errorTexts): + 11 cardDebt*
    // texts (new card_debt area, incl. cardDebtPayNowNoCard); merged on top
    // of P1b (main 92c31278): en 2867 -> 2889, fr and sv 2090 -> 2101.
    // (Merged with new #812 = rider main 0e6a5a8b Release 3: counts and hashes recomputed.)
    // D-3 (payment_screen area): + 29 Add card / Add Payment Method texts
    // (on top of the above: en 2925 -> 2983 with their @ notes, fr and sv
    // 2119 -> 2148).
    // (Merged with new #814 (Release 3): counts and hashes recomputed.)
    // D-V (payment_screen area): + 8 voucher sheet texts (on top of the
    // above: en 2983 -> 2999, fr and sv 2148 -> 2156).
    // (Merged with new #816 (Release 3): counts and hashes recomputed.)
    // D-4a (payment_screen area): + 4 Confirming / declined sheet texts
    // (en 2987 -> 2995, fr and sv 2150 -> 2154).
    // (Merged with new #817 (Release 3): counts and hashes recomputed.)
    // D-4b (payment_screen area): + 2 payment agreement sheet texts
    // (en 2995 -> 2999, fr and sv 2154 -> 2156).
    // (Merged with new #819 (Release 3): counts and hashes recomputed.)
    // P2c base merge (#816 + #810): both sides' texts (en 2949 + 22 -> 2971,
    // fr and sv 2131 + 11 -> 2142).
    // Payment screens D-7 (ride area): + 3 pay row texts (en 2971 -> 2977
    // with their @ notes, fr and sv 2142 -> 2145).
    // (Merged with new #822 (Release 3 line-up): counts and hashes recomputed.)
    // Wave 2 D (card_debt_pay area): + 3 Pay now texts
    // (en 3039 -> 3045, fr and sv 2176 -> 2179; merged with #815 067d23d2).
    // (Merged with W1 #830 745d35ac, + its platform_pay text: recomputed.)
    // Wave 2 E (wallet_tab area, merged with D #832 3bbc4207): + 6 texts
    // (en 3047 -> 3059 with their @ notes, fr and sv 2180 -> 2186).
    // c4 Ride details + method switch (#828): + the ride_details area (9 keys).
    // (Merged into W2 switch layer 2: counts and hashes recomputed.)
    // (Merged with #815 top 89395d49: counts and hashes recomputed.)
    // (Merged with W1 #830 745d35ac, platform_pay: recomputed.)
    // (E merged with S #831 48d9a5b7: both sides, counts and hashes recomputed.)
    // 2026-12-21 (#842 pay-size): walletGiftHint and usedFirstYourMethod take
    // the owner-approved wallet text (ending full stops); en/fr/sv recomputed.
    // 2026-12-22 (job 15): cardCheckNoMoney is the box title, its second
    // sentence is + cardCheckOnlyCard (payment_screen).
    // The unpaid card ride (card_debt_pay area): + tryNeedsYou, tryStopped,
    // and from contract 0.18.245 maxTries and holdShownCredit.
    // Later ride, one key (reservations area): + resEarlierBooked
    // (en 3077 -> 3078, fr and sv 2195 -> 2196).
    // Bank check of a raise / route change (ride_details area):
    // + walletNoHigherPrice (en 3078 -> 3080, fr and sv 2196 -> 2197).
    // 2026-12-22 (job 2, B11): + scUpgradePickupLineMethod (searching_cancel).
    // Ride Check (contract 0.18.233): + rcLine* (4) and rcInfo* (3) without
    // numbers; sv rcIsEverythingOk and rcImOk say "OK" as the contract does.
    // Plan job 19: + supportTopicClosed (en with its @ note, fr, sv),
    // + supportTopicClosedNoChooser.
    // Contract 0.18.231: + supportRatingTitle, supportRatingThanks,
    // supportTicketLimit, supportMessageLimit,
    // supportStatusSolved, - supportCommentSend;
    // supportCommentHint as in the approved picture.
    // 2026-12-22 (job 16): fdAdjustPill = "Adjust location" (searching_screen).
    // 2026-12-22 (owner: the same selected payment method): + payCardInApp
    // (searching_sheet area): en 3119 -> 3121, fr and sv 2221 -> 2222.
    // Row L-SUPPORT-RIDER-SMALL (session G, G4): + resBlockedCancel
    // (reservations area), supportTicketClosedNote new words: en 3121 ->
    // 3123, fr and sv 2222 -> 2223.
    // Rider train 7 (E8, D17): fr resPausedCancel keeps main's "programmée"
    // next to resBlockedCancel, with G11's new words; fr hash recomputed.
    // 2026-12-22 (job 13, B8): + cardRefundRowTitle, cardRefundRowDays,
    // cardRefundRowRest (payments). Merged onto the support head (C8):
    // en 3119 -> 3125, fr and sv 2221 -> 2224, hashes recomputed.
    // Decision 98 (owner 2026-12-22): fr whereTo is "Où allez-vous ?", one
    // line on a small phone; fr hash recomputed, counts unchanged.
    // Rider train 8 (D, 2026-12-22): train 7 and main 79424e46 (#897) both
    // add words: en 3125 + 6 = 3131, fr and sv 2224 + 3 = 2227; hashes
    // recomputed on the merged files.
    // Decision 96 (late-search words): + lateSearchHeading, lateSearchKeep
    // (search): en 3125 -> 3129, fr and sv 2224 -> 2226; merged with
    // decision 98, fr hash recomputed. ANSWERS-G 21:12: + lateSearchShort:
    // en 3129 -> 3131, fr and sv 2226 -> 2227. ANSWERS-G 21:26: sv
    // lateSearchKeep "Fortsätt" (as fr "Continuer"); sv hash recomputed.
    // Rider train 8: + decision 96 (9992a6f2) on train 7 and #897: en 3131
    // + 6 = 3139, fr and sv 2227 + 3 = 2230; hashes recomputed on the merged
    // files.
    // + rtNoConnection (M18 short banner 65fff9a1): en +2, fr and sv +1;
    // hashes recomputed on the merged files (train 10).
    // + g7RouteNotMadeAfterYes (493a1447, train 11): en 3139 -> 3141, fr
    // and sv 2231 -> 2232; hashes recomputed on the merged files.
    // Plan job 21 (contract 0.18.244 longRide): + longRide* (20). Receipt
    // train on #903: en 3141 -> 3181, fr and sv 2232 -> 2252; hashes
    // recomputed on the merged files.
    // Job 21 (long_ride area): + longRideLine (en with its @ note):
    // en 3181 -> 3183, fr and sv 2252 -> 2253 (receipt train).
    // L-PAY-REFUSAL-WORDS: + paymentMethodComingSoonOther,
    // paymentCardRemoved: en 3141 -> 3145, fr and sv 2232 -> 2234; hashes
    // recomputed.
    // L-PAY-REFUSAL-WORDS: joined after the receipt train; hashes
    // recomputed on the merged files.
    // L-RESCHEDULE-402-WORDS: + resErrEditCardCheck, resErrEditCardDeclined:
    // en 3141 -> 3145, fr and sv 2232 -> 2234; hashes recomputed.
    // L-RESCHEDULE-402-WORDS: joined after the receipt train; hashes
    // recomputed on the merged files.
    // + promotionOfferMethod and the new promotionOfferEnded words (J3
    // 83a02722 on main 29341040): en 3191 -> 3193, fr and sv 2257 -> 2258;
    // hashes recomputed.
    // + decision 122 card renewal words (E, 6 keys) on main f2588dc0:
    // hashes recomputed on the merged files.
    // L-LATER-DOUBLE (contract 0.18.247 bookLater.sameBooked.texts): +
    // laterSameBooked* (5): en 3193 -> 3203, fr and sv 2258 -> 2263; hashes
    // recomputed.
    // Both together on rider main: en 3193 + 10 + 12 = 3215, fr and sv
    // 2258 + 5 + 6 = 2269; hashes recomputed on the merged files.
    // Q48 on #909: + paymentSwitchKeepsMethod (0.18.252 switchDeclined) and
    // the new paymentSwitchLocked words (0.18.253): en 3215 -> 3217, fr and sv
    // 2269 -> 2270; hashes recomputed.
    // Owner 2026-12-23, the new Set pickup (pickup_spot area): + 6 texts: en
    // 3217 -> 3229 (each with its @ note), fr and sv 2270 -> 2276; hashes
    // recomputed.
    // Plan job 10 (promo_info area): + promoInfo* (4): en 3217 -> 3225 with
    // their @ notes, fr and sv 2270 -> 2274; hashes recomputed.
    // Main 2026-12-23 (the receipt's card line): + 1 text: en 3261 -> 3263 with
    // its @ note, fr and sv 2292 -> 2293; hashes recomputed.
    // Decision 237 (pickup_spot): + 1 text: en 3263 -> 3265 with its @ note,
    // fr and sv 2293 -> 2294; hashes recomputed.
    // Decisions 243 to 247 (the cancel question of the long search): en 3265 ->
    // 3268, fr and sv stay 2294; hashes recomputed.
    // The pay in the car story (searching_sheet): + 6 texts: en 3268 -> 3280,
    // fr and sv 2294 -> 2300; hashes recomputed.
    // Decisions 301 to 303 (the cancel sheets): en 3280 -> 3290, fr and sv
    // 2300 -> 2305. Joined with rider main 8c5d47df (L-REFUND-SAME-METHOD H4,
    // + cardRefundRowTitleMethod) and decision 295 (searchPayInCarLine became
    // searchPaymentLine), + cancelTile* (8, the short words of the tiles): en
    // 3308, fr and sv 2314; hashes recomputed on the merged files.
    // Joined with rider main 064e93db (+ paymentNotForBusiness,
    // paymentMethodRequiredFirst, cardPaymentsDown): en 3308 -> 3314, fr and
    // sv 2314 -> 2317; hashes recomputed on the merged files.
    // L-SMALL-WORDS (3B, 2026-12-23): two French colons of the app's own
    // words get the no-break space; fr count unchanged, its hash recomputed.
    // Rider look 2026-12-24 (the menu's Support card, approved picture): +
    // menuStartChat: en 3314 -> 3315, fr and sv 2317 -> 2318; hashes recomputed.
    // Share my location, asked once (owner 2026-12-24): + liveShareAskBody,
    // liveShareNoticeTitle, liveShareNoticeBody (live_location area): en 3315
    // -> 3321 with their @ notes, fr and sv 2318 -> 2321; hashes recomputed.
    // SPEC-DRIVER-HERE.md (owner 2026-12-25): + the words of the driver sheet
    // (driver_here area): en 3321 -> 3329 with their @ notes, fr and sv 2321 -> 2325;
    // hashes recomputed.
    // The Notification page's four sections (owner 2026-12-25): the new area
    // notification_page: en 3329 -> 3355 with their @ notes, fr and sv 2325 ->
    // 2338; hashes recomputed.
    // A blocked rider's own booked ride (blocked_pairs area): + 2 texts: en
    // 3329 -> 3333 with their @ notes, fr and sv 2325 -> 2327; hashes
    // recomputed.
    // Support screens (owner 2026-12-25): + supportFilterAll, -Finished,
    // -Cancelled, -Empty, supportClearDate, supportWithoutRide: en 3329 ->
    // 3341 with their @ notes, fr and sv 2325 -> 2331; hashes recomputed.
    // Support look, second round (2026-12-25): one French word for a
    // ride in Support (course); counts unchanged, fr's hash recomputed.
    // The Personal / Business button (owner 2026-12-25): + switchToProfile:
    // en 3329 -> 3331 with its @ note, fr and sv 2325 -> 2326; hashes
    // recomputed.
    // Support list, the last words (2026-12-25): + supportYouWrote,
    // supportMoveraWrote, as the driver app has them: en 3341 -> 3345 with
    // their @ notes, fr and sv 2331 -> 2333; hashes recomputed.
    // The foot of an ended conversation says closed (owner 2026-12-25): sv
    // stängd, fr fermée; counts unchanged, their hashes recomputed.
    // Both joined for build 169: counts and hashes recomputed.
    // Get help with this ride as a conversation (owner 2026-12-25): +
    // rideHelpWelcome, rideHelpTellUs: en 3377 -> 3381 with their @ notes,
    // fr and sv 2349 -> 2351; hashes recomputed.
    // The info sheet of Rides (owner 2026-12-27): + ridesInfoText,
    // ridesInfoHelp: en 3381 -> 3385 with their @ notes, fr and sv 2351 ->
    // 2353; hashes recomputed.
    // The menu banner's words as real text (owner 2026-12-27, plan B): +
    // menuBannerTitle, menuBannerBody: en 3385 -> 3389 with their @ notes,
    // fr and sv 2353 -> 2355; hashes recomputed.
    // Support chat, the AI first (contract v0.18.323): + supportAiName,
    // -Agent, -Writing, -Welcome, -TellMe: en 3381 -> 3391 with their @ notes,
    // fr and sv 2351 -> 2356; hashes recomputed.
    // Both joined (Orbit repair 2026-12-29, rider main 68746ddc + the AI
    // part 815a0c3c): en 3389 -> 3399, fr and sv 2355 -> 2360; hashes
    // recomputed.
    // Orbit (owner 2026-12-29, choice a): supportAiName = Orbit in en, fr, sv
    // and its @ note; fr supportAiAgent with the typographic apostrophe;
    // counts unchanged, hashes recomputed.
    // Train C join 2026-12-30: rider main b617097b (contract 0.18.293, a
    // refund given back by hand, + 2 texts) merged in: en 3399 -> 3403, fr
    // and sv 2360 -> 2362; hashes recomputed on the merged files.
    // New rider design, Home (2027-01-02): + the 18 home_new texts; nothing
    // before them lost or changed: en 3403 -> 3436 with their @ notes, fr and
    // sv 2362 -> 2380; hashes recomputed.
    // New rider design (owner 2027-01-02): the five short wallet texts of his
    // picture (wallet_tab, wallet_history); hashes recomputed.
    // Joined (A + B + C + D): both of the above; hashes recomputed.
    const before = {
      'en': (
        'eed4b36fdc095b8fcf7fd2d7894230d91aee20f640ce7deb8e811701eee7ab16',
        3436,
      ),
      'fr': (
        '46d6486ae9c4573e426e9dbe1938105a924fb59985b81a254234c0397e9898af',
        2380,
      ),
      'sv': (
        '178f4e749d47320db353390db689f850a44676f29d18599d93dac665ad1db867',
        2380,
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
