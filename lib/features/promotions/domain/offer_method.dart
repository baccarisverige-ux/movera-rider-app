import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';

/// The methods the server gives a discount for since contract 0.18.247
/// (movera-server src/promotions/wire.ts): pay in car and every card method.
const _discountMethods = {'cash', 'card', 'apple_pay', 'google_pay'};

/// "Search again": the ended ride had a discount and the server's new price
/// for [brand] has none because of the method. False for a method that takes
/// the discount: there the offer itself is over.
bool offerLostByMethod({
  required bool hadDiscount,
  required RideQuote quote,
  required String? brand,
}) {
  final method = quotePaymentMethodOf(brand);
  return hadDiscount &&
      quote.appliedOffMinor <= 0 &&
      method != null &&
      !_discountMethods.contains(method);
}
