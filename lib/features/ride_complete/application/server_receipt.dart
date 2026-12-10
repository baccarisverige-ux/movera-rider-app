import 'package:movera_rider/app/config/combined_demo.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';

/// The parts of the server's receipt (contract v0.18.10 `finish.receipt`,
/// `GET /trips/{tripId}/receipt`) the trip details add: "Avslutad i förtid"
/// with who ended it, an earlier unpaid fee, the tip and refunds.
class ServerReceipt {
  const ServerReceipt({
    this.endedEarly = false,
    this.endedBy,
    this.tip,
    this.debtIncluded,
    this.refunded,
    this.total,
    this.cashPaid,
    this.paymentMethod,
    this.walletPaid,
    this.moveraCredit,
  });

  /// Lane B job 1 (contract 0.18.209 `contract.json#moveraCredit`): the
  /// receipt's `walletPaid` (the part the Movera Wallet paid).
  final Money? walletPaid;

  /// Lane B job 1 (contract 0.18.209 `contract.json#moveraCredit`): what
  /// Movera paid the driver for its discount on a pay-in-car trip = total −
  /// walletPaid − cashPaid, only when the fare has a `discount` line
  /// `paidBy: movera` (never above that discount). Null when there is none:
  /// switch `money.moveraCredit.enabled` OFF (the rider paid the full fare),
  /// a discount the rider pays, a card trip or an older server.
  final Money? moveraCredit;

  /// G33 (contract v0.18.78 `finish.payInCarLine`): the receipt's
  /// `cashPaid`, what the rider paid the driver in the car; after a reload
  /// the summary's pay-in-car line takes its amount from here.
  final Money? cashPaid;

  /// The receipt's `paymentMethod` (`cash | card | apple_pay | wallet`).
  final String? paymentMethod;

  /// The receipt's `total` (what the rider paid for the trip), so History
  /// shows the server's receipt, not the phone's copy (live sweep M-11).
  final Money? total;

  final bool endedEarly;

  /// `rider | driver`.
  final String? endedBy;
  final Money? tip;
  final Money? debtIncluded;
  final Money? refunded;

  static ServerReceipt? tryParse(Map<String, dynamic> json) {
    if (json['tripId'] is! String) return null;
    // v0.18.205 guest booking R6: memory only.
    GuestNames.instance.readTrip(json);
    final tip = json['tip'];
    final by = json['endedBy'];
    final method = json['paymentMethod'];
    final refunded = Money.fromWire(json['refunded']);
    return ServerReceipt(
      endedEarly: json['endedEarly'] == true,
      endedBy: by is String ? by : null,
      tip: tip is Map ? Money.fromWire(tip['amount']) : null,
      debtIncluded: Money.fromWire(json['debtIncluded']),
      refunded: refunded != null && refunded.amountMinor > 0 ? refunded : null,
      total: Money.fromWire(json['total']),
      cashPaid: Money.fromWire(json['cashPaid']),
      paymentMethod: method is String ? method : null,
      walletPaid: Money.fromWire(json['walletPaid']),
      moveraCredit: _moveraCredit(json),
    );
  }

  /// The server's numbers only: the receipt's total, walletPaid and cashPaid
  /// and its `discount` fare line paid by Movera.
  static Money? _moveraCredit(Map<String, dynamic> json) {
    if (json['paymentMethod'] != 'cash') return null;
    final total = Money.fromWire(json['total']);
    final cash = Money.fromWire(json['cashPaid']);
    final lines = json['fareLines'];
    if (total == null || cash == null || lines is! List) return null;
    final wallet = Money.fromWire(json['walletPaid']);
    var discount = 0;
    for (final line in lines) {
      if (line case {'code': 'discount', 'paidBy': 'movera'}) {
        final amount = Money.fromWire(line['amount']);
        if (amount == null || amount.currency != total.currency) continue;
        discount += amount.amountMinor.abs();
      }
    }
    if (discount <= 0 || cash.currency != total.currency) return null;
    final walletMinor = wallet != null && wallet.currency == total.currency
        ? wallet.amountMinor
        : 0;
    final paidByMovera = total.amountMinor - walletMinor - cash.amountMinor;
    if (paidByMovera <= 0) return null;
    return Money(
      paidByMovera < discount ? paidByMovera : discount,
      total.currency,
    );
  }

  /// Reads the receipt; null when there is none yet (`receipt_not_ready`),
  /// on the mock transport, or on any failure (the local details stay).
  static Future<ServerReceipt?> load(String tripId, {ApiClient? api}) async {
    final client = api ?? AppScope.instance.api;
    if (CombinedDemo.on && tripId.trim().isNotEmpty) {
      // COMBINED-TEST branch only: the server's receipt (when any) shown
      // as a pay-in-car trip with the demo discount and wallet part.
      Map<String, dynamic>? served;
      if (client.contractWire) {
        try {
          served = await client.get(client.tripPath(tripId, 'receipt'));
        } catch (error) {
          AppLog.warning(
            'ride.receipt.demo_not_read',
            extra: {'rideId': tripId, 'error': '$error'},
          );
        }
      }
      return tryParse(CombinedDemo.receipt(tripId, served));
    }
    if (!client.contractWire || tripId.trim().isEmpty) return null;
    try {
      return tryParse(await client.get(client.tripPath(tripId, 'receipt')));
    } catch (error) {
      AppLog.warning(
        'ride.receipt.not_read',
        extra: {'rideId': tripId, 'error': '$error'},
      );
      return null;
    }
  }
}
