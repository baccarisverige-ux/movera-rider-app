// PROMOTIONS a4 (Lane B job 2, plan/PROMOTIONS-STEPS-S2.md): the contract
// 0.18.213 draft `Quote.appliedDiscount {source, id, amount, paidBy}` and
// `Quote.betterOfferHint`. One discount per ride (P1): the quote carries one.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';

Map<String, dynamic> _quote({Object? appliedDiscount, Object? hint}) => {
  'quoteId': 'q1',
  'categoryId': 'economy',
  'total': {'amountMinor': 9000, 'currency': 'SEK'},
  'fareLines': [
    {
      'code': 'base',
      'amount': {'amountMinor': 10000, 'currency': 'SEK'},
    },
    {
      'code': 'discount',
      'amount': {'amountMinor': -1000, 'currency': 'SEK'},
    },
  ],
  'expiresAt': '2030-01-01T00:00:00Z',
  'appliedDiscount': ?appliedDiscount,
  'betterOfferHint': ?hint,
};

void main() {
  test('a voucher discount is read with its source, id and amount', () {
    final q = ApiQuoteRepository.contractQuoteOf(
      _quote(
        appliedDiscount: {
          'source': 'voucher',
          'id': 'v-1',
          'amount': {'amountMinor': 1000, 'currency': 'SEK'},
          'paidBy': 'movera',
        },
      ),
    )!;
    final d = q.appliedDiscount!;
    expect(d.source, DiscountSource.voucher);
    expect(d.id, 'v-1');
    expect(d.amount.amountMinor, 1000);
    expect(d.amount.currency, 'SEK');
    expect(d.paidByMovera, isTrue);
    expect(q.discountMinor, 1000);
  });

  test('promotion and invite sources are read', () {
    for (final (wire, source) in [
      ('promotion', DiscountSource.promotion),
      ('invite', DiscountSource.invite),
    ]) {
      final d = AppliedDiscount.fromWire({
        'source': wire,
        'id': 'p-1',
        'amount': {'amountMinor': 500, 'currency': 'SEK'},
        'paidBy': 'movera',
      });
      expect(d?.source, source);
    }
  });

  test('a negative wire amount is kept positive, as the discount line', () {
    final d = AppliedDiscount.fromWire({
      'source': 'promotion',
      'id': 'p-1',
      'amount': {'amountMinor': -700, 'currency': 'SEK'},
    });
    expect(d?.amount.amountMinor, 700);
  });

  test('a malformed discount is no discount (never invented)', () {
    for (final bad in <Object?>[
      'voucher',
      {
        'source': 'coupon',
        'id': 'x',
        'amount': {'amountMinor': 1, 'currency': 'SEK'},
      },
      {
        'source': 'voucher',
        'amount': {'amountMinor': 1, 'currency': 'SEK'},
      },
      {'source': 'voucher', 'id': 'x'},
      {
        'source': 'voucher',
        'id': 'x',
        'amount': {'amountMinor': 0, 'currency': 'SEK'},
      },
    ]) {
      expect(AppliedDiscount.fromWire(bad), isNull, reason: '$bad');
    }
  });

  test('a discount in another currency than the quote is dropped', () {
    final q = ApiQuoteRepository.contractQuoteOf(
      _quote(
        appliedDiscount: {
          'source': 'voucher',
          'id': 'v-1',
          'amount': {'amountMinor': 1000, 'currency': 'EUR'},
        },
      ),
    )!;
    expect(q.appliedDiscount, isNull);
  });
}
