import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_selection/domain/booking_mode.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';

/// L-LATER-POPUP-HOLD: the price-rise popup of Book later showed the full
/// card hold (quote.cardHold), not the hold less the part Movera credit
/// pays, as Book now and the line above Confirm show it
/// (L-CREDIT-PART-HOLD-TEXT: ceil((total - credit) x 115 %), 0 when the
/// credit pays all). Both popups now ask with the same hold.
void main() {
  RideQuote quote() => RideQuote(
    id: 'q_hold',
    rideType: 'economy',
    totalMinor: 20000,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    cardHold: const Money(23000, 'SEK'),
  );

  final card = SavedCard.demo.methodBrand;

  for (final (credit, hold) in [
    (0.0, 23000),
    (50.0, 17250),
    (33.33, 19168),
    (200.0, 0),
  ]) {
    test('credit $credit: the popup asks with a hold of $hold', () {
      final selection = RideSelectionController(
        bookingMode: BookingMode.scheduled,
      );
      addTearDown(selection.dispose);
      selection
        ..useWalletFirst = credit > 0
        ..setWalletBalance(credit);
      expect(selection.holdToAsk(card, quote()), Money(hold, 'SEK'));
    });
  }

  test('pay in car: no hold to ask', () {
    final selection = RideSelectionController(
      bookingMode: BookingMode.scheduled,
    );
    addTearDown(selection.dispose);
    expect(selection.holdToAsk('cash', quote()), isNull);
  });

  test('Book later and Book now ask with the same hold', () {
    for (final file in [
      'lib/features/ride_selection/presentation/select_ride_book_scheduled.dart',
      'lib/features/ride_selection/presentation/select_ride_book_now.dart',
    ]) {
      final source = File(file).readAsStringSync();
      // The raw quote hold is never what a popup shows.
      expect(source, isNot(contains('CardHold.shownFor(')), reason: file);
      expect(source, contains('_selection.holdToAsk('), reason: file);
    }
  });
}
