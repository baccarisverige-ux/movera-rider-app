import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';

/// "Search again": the ended ride had a discount and the server's new price
/// for [brand] has none. The server gives a discount for pay in car only
/// (movera-server src/promotions/wire.ts), so with another method that is
/// the reason; with pay in car the offer itself is over (false).
bool offerLostByMethod({
  required bool hadDiscount,
  required RideQuote quote,
  required String? brand,
}) {
  final method = quotePaymentMethodOf(brand);
  return hadDiscount &&
      quote.appliedOffMinor <= 0 &&
      method != null &&
      method != 'cash';
}
