import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/trip_projection_wire.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';

/// PROMOTIONS price (contract 0.18.213): after a trip's fare changed (a
/// raise, an upgrade, a route change) the discount shown is read again at
/// once, so the price on screen is never worked out from an old discount.
///
/// The fresh trip decides. Before boarding the server may drop the
/// Movera-paid discount line after a route change or an upgrade (boarding
/// applies it again): then the trip has no discount line and the screen
/// shows the full fare. A discount is never kept, or made up, without a
/// discount line on the fresh trip.
abstract final class TripDiscountRefresh {
  /// The discount to show for trip [tripId] now that its fare is
  /// [fareMajor], in minor units of [currency]:
  /// * the Movera discount line of [answer], when the command's answer
  ///   carries the trip's fare lines;
  /// * else the line of the whole trip, read again from the server;
  /// * 0 when that read fails or the trip has no such line.
  ///
  /// [lastMinor] is the discount shown until now. A trip that had none and
  /// whose answer names no fare lines asks nothing and stays at 0, so a
  /// trip without a promotion makes exactly the requests it made before.
  static Future<int> after({
    required int lastMinor,
    required String? tripId,
    required String currency,
    required double fareMajor,
    Map<dynamic, dynamic>? answer,
    ApiClient? api,
  }) async {
    final fareMinor = Money.fromLegacyMajor(fareMajor, currency).amountMinor;
    if (answer != null && answer['fareLines'] is List) {
      return TripDiscount.minorOf(
        answer,
        currency: currency,
        fareMinor: fareMinor,
      );
    }
    final id = tripId?.trim();
    if (lastMinor <= 0 || id == null || id.isEmpty) return 0;
    try {
      final client = api ?? AppScope.instance.api;
      final read = await client.get(client.tripPath(id));
      final trip = tripProjectionOf(read) ?? read;
      return TripDiscount.minorOf(
        trip,
        currency: currency,
        fareMinor: fareMinor,
      );
    } catch (_) {
      // Not confirmed by the trip: no discount is shown.
      return 0;
    }
  }
}
