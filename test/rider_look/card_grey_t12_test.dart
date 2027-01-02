// T12 (owner, mock-payment-lighter-grey.png): the cards on every rider
// screen (Home, Plan your ride, Payment, Wallet, Activity, Account) are
// 248 248 251. Only the card fill: Where to's grey, the words, the icons,
// the tab tracks and Home's places chip stay as they are.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/menu_look.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

void main() {
  test('the cards are 248 248 251', () {
    expect(RiderLook.clearCard, const Color(0xFFF8F8FB));
  });

  test('the menu cards are white (owner 2027-01-02, new rider design)', () {
    expect(menuCard, Colors.white);
  });

  test(
    'what is not a card stays: Where to, the tab tracks, the places chip',
    () {
      // New rider design (2027-01-02): a white box; the chip a little darker.
      expect(WhereToCard.fill, Colors.white);
      expect(RiderLook.clearGround, const Color(0xFFFAFAFB));
      expect(PremiumTopActions.chip, const Color(0xFFF3F4F6));
      expect(RiderLook.clearBoxLine, const Color(0xFFE8E9EC));
      expect(RiderLook.ink, const Color(0xFF1B1C20));
    },
  );
}
