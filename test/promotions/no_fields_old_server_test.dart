// PROMOTIONS a4: an older server (no promotions fields) reads exactly as
// today: no applied discount, no hint, no look/terms on a promotion, and the
// setting reads OFF.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/domain/promotions_setting.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';

void main() {
  test('a quote without the fields has no discount and no hint', () {
    final q = ApiQuoteRepository.contractQuoteOf({
      'quoteId': 'q1',
      'categoryId': 'economy',
      'total': {'amountMinor': 12000, 'currency': 'SEK'},
      'fareLines': <Object>[],
      'expiresAt': '2030-01-01T00:00:00Z',
    })!;
    expect(q.appliedDiscount, isNull);
    expect(q.betterOfferHint, isFalse);
    expect(q.discountMinor, 0);
  });

  test('an old promotion keeps reading, with the default look', () {
    final p = RiderPromotion.fromJson({
      'id': 'p1',
      'title': 'Spring',
      'percentOff': 20,
      'ridesLeft': 3,
    })!;
    expect(p.textColour, RiderPromotion.defaultTextColour);
    expect(p.priceTagColour, RiderPromotion.defaultPriceTagColour);
    expect(p.designs, isEmpty);
    expect(p.minFareMinor, isNull);
    expect(p.oneOfferPerRide, isTrue);
  });

  test('the setting is OFF when the country document has none', () {
    expect(PromotionsSetting.fromWire(null).enabled, isFalse);
    expect(PromotionsSetting.fromWire({'promotions': {}}).enabled, isFalse);
    expect(
      PromotionsSetting.fromWire({
        'promotions': {'enabled': 'yes'},
      }).enabled,
      isFalse,
    );
    expect(
      PromotionsSetting.fromWire({
        'promotions': {'enabled': true},
      }).enabled,
      isTrue,
    );
  });
}
