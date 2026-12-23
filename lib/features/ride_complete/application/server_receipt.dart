import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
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
    this.cardPart,
    this.cardPaid,
    this.cardOpen,
    this.receiptNumber,
    this.longerRide,
  });

  /// Job 21 (contract `longRide.price.line`): the receipt's `delay` fare
  /// line, the part above the agreed price of a longer ride the rider
  /// accepted. It is in [total]. Null when there is none.
  final Money? longerRide;

  /// Contract v0.18.209 `moveraCredit.receiptNumber` (owner 2026-12-11):
  /// the running receipt number of the paid end (`SE-2027-000123`), as
  /// sent when it has the contract's form; null on an older trip or server.
  final String? receiptNumber;

  /// Lane B job 1 (contract 0.18.209 `contract.json#moveraCredit`): the
  /// receipt's `walletPaid` (the part the Movera Wallet paid).
  final Money? walletPaid;

  /// Lane B job 1 (contract 0.18.209 `contract.json#moveraCredit.views` /
  /// `labels`): the part of the fare Movera paid the driver on a pay-in-car
  /// trip ("Movera promotion"). It is the server's number: the receipt's
  /// `discount` fare line `paidBy: movera`, never worked out here. Null
  /// when there is none: switch `money.moveraCredit.enabled` OFF (the rider
  /// paid the full fare and the line is ignored for money), a discount the
  /// rider pays or an older server. On a card ride it needs the server's
  /// `cardPart` ([TripDiscount.cardOffOf]).
  final Money? moveraCredit;

  /// Plan job 3 (owner 2026-12-22, a promotion on a card ride): the card
  /// pays the total, less the wallet part, less [moveraCredit].
  bool get paidByCard => TripDiscount.byCard(paymentMethod);

  /// What the ride costs the rider: on a card ride [total] less
  /// [moveraCredit]; else [total], as before.
  Money? get riderTotal => switch ((total, moveraCredit)) {
    (final total?, final credit?) when paidByCard => total - credit,
    _ => total,
  };

  /// What the card has to pay: the server's `cardPart`, only when it, the
  /// wallet part and [moveraCredit] add up to [total]. Null otherwise and on
  /// a ride not paid by card.
  final Money? cardPart;

  /// L-RECEIPT-PAID-BY-CARD (Fable 1, 2026-12-22; contract 0.18.247): what
  /// was really taken from the card until now, also when 0. Null on an older
  /// server and on a ride not paid by card.
  final Money? cardPaid;

  /// What is still to be paid by card, null when nothing is and when the
  /// server does not send [cardPaid] with it. It and
  /// [cardPaid] can be less than [cardPart] (a part forgiven or paid with
  /// credit): the app never works out or shows that difference.
  final Money? cardOpen;

  /// The server says that the card paid nothing: no card is named.
  bool get cardPaidNothing => cardPaid?.amountMinor == 0;

  /// The amount beside the card's name: [cardPaid], or [cardPart] from a
  /// server that does not send it. Null when the card paid nothing.
  Money? get cardAmount => cardPaidNothing ? null : cardPaid ?? cardPart;

  /// [cardAmount] as a row under the total: only when the total alone does
  /// not say it (a wallet part, or a part that was not taken).
  Money? get cardRow {
    final alone =
        walletPart == null && (cardPaid == null || cardPaid == riderTotal);
    return alone ? null : cardAmount;
  }

  /// What the rider paid the driver in the car: [cashPaid], only on a
  /// pay-in-car ride and only when it, the wallet part and [moveraCredit]
  /// add up to [total].
  Money? get carPaid {
    final (total, cash) = (this.total, cashPaid);
    if (paymentMethod != 'cash' || total == null || cash == null) return null;
    final parts =
        cash.amountMinor +
        (walletPaid?.amountMinor ?? 0) +
        (moveraCredit?.amountMinor ?? 0);
    return cash.currency == total.currency && parts == total.amountMinor
        ? cash
        : null;
  }

  /// The wallet's part of [total], to name beside the rest: null when it
  /// paid nothing, on a ride paid by the wallet alone, and when it does not
  /// fit in [total] beside [moveraCredit] (L-RECEIPT-WALLET-ROW).
  Money? get walletPart {
    final (wallet, total) = (walletPaid, this.total);
    if (wallet == null || total == null) return null;
    if (!wallet.isPositive || wallet.currency != total.currency) return null;
    if (paymentMethod == 'wallet') return null;
    final used = wallet.amountMinor + (moveraCredit?.amountMinor ?? 0);
    return used <= total.amountMinor ? wallet : null;
  }

  /// [debtIncluded], an old unpaid fee paid with this ride: it is inside
  /// [total]. Null when it does not fit in it.
  Money? get oldFee {
    final (total, fee) = (this.total, debtIncluded);
    if (total == null || fee == null || !fee.isPositive) return null;
    final rest = total.amountMinor - (longerRide?.amountMinor ?? 0);
    return fee.currency == total.currency && fee.amountMinor <= rest
        ? fee
        : null;
  }

  /// The ride's own price in [total]: without [longerRide] and [oldFee].
  Money? get rideOnly {
    final total = this.total;
    if (total == null) return null;
    final other = (longerRide?.amountMinor ?? 0) + (oldFee?.amountMinor ?? 0);
    return Money(total.amountMinor - other, total.currency);
  }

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
    final credit = _moveraCredit(json);
    final taken = _cardMoney(json, 'cardPaid');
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
      moveraCredit: credit,
      cardPart: _cardPart(json, credit),
      cardPaid: taken,
      cardOpen: switch (_cardMoney(json, 'cardOpen')) {
        final open? when open.isPositive && taken != null => open,
        _ => null,
      },
      receiptNumber: receiptNumberOf(json['receiptNumber']),
      longerRide: _longerRide(json),
    );
  }

  /// The card ride's amount [key], in the ride's currency and not below 0.
  static Money? _cardMoney(Map<String, dynamic> json, String key) {
    final amount = Money.fromWire(json[key]);
    if (amount == null || !TripDiscount.cardTrip(json)) return null;
    return amount.currency == Money.fromWire(json['total'])?.currency &&
            amount.amountMinor >= 0
        ? amount
        : null;
  }

  static Money? _cardPart(Map<String, dynamic> json, Money? credit) {
    final total = Money.fromWire(json['total']);
    final card = Money.fromWire(json['cardPart']);
    final wallet = Money.fromWire(json['walletPaid']);
    if (total == null || card == null || !TripDiscount.cardTrip(json)) {
      return null;
    }
    if (card.currency != total.currency || card.amountMinor < 0) return null;
    if (wallet != null && wallet.currency != total.currency) return null;
    final parts =
        card.amountMinor +
        (wallet?.amountMinor ?? 0) +
        (credit?.amountMinor ?? 0);
    return parts == total.amountMinor ? card : null;
  }

  static Money? _longerRide(Map<String, dynamic> json) {
    final total = Money.fromWire(json['total']);
    final lines = json['fareLines'];
    if (total == null || lines is! List) return null;
    for (final line in lines) {
      if (line is! Map || line['code'] != 'delay') continue;
      final amount = Money.fromWire(line['amount']);
      if (amount == null || amount.currency != total.currency) return null;
      final part = amount.amountMinor;
      return part > 0 && part <= total.amountMinor ? amount : null;
    }
    return null;
  }

  /// Contract v0.18.209 `moveraCredit.receiptNumber.pattern`.
  static final RegExp _receiptNumber = RegExp(r'^[A-Z]{2}-[0-9]{4}-[0-9]{6,}$');

  /// The number as sent when it has the contract's form, else null.
  static String? receiptNumberOf(Object? raw) =>
      raw is String && _receiptNumber.hasMatch(raw) ? raw : null;

  /// The receipt's `discount` fare line(s) `paidBy: movera`, as sent. The
  /// receipt gets its Movera rows only when its own numbers agree with that
  /// line: cashPaid + walletPaid + the line = total to the minor unit
  /// (contract `moveraCredit.cashDue`). With the switch OFF the line is
  /// ignored for money (the rider paid the full fare), so they do not agree
  /// and the receipt stays today's. This is a check of the server's rows,
  /// not a price worked out on the phone.
  ///
  /// A card ride: the same check, with the server's `cardPart` for the cash
  /// ([TripDiscount.cardOffOf]).
  static Money? _moveraCredit(Map<String, dynamic> json) {
    final total = Money.fromWire(json['total']);
    if (total != null && TripDiscount.cardTrip(json)) {
      final off = TripDiscount.cardOffOf(json);
      return off > 0 ? Money(off, total.currency) : null;
    }
    if (json['paymentMethod'] != 'cash') return null;
    final cash = Money.fromWire(json['cashPaid']);
    final lines = json['fareLines'];
    if (total == null || lines is! List) return null;
    if (cash?.currency != total.currency) return null;
    var line = 0;
    for (final fareLine in lines) {
      if (fareLine case {'code': 'discount', 'paidBy': 'movera'}) {
        final amount = Money.fromWire(fareLine['amount']);
        if (amount == null || amount.currency != total.currency) return null;
        line += amount.amountMinor.abs();
      }
    }
    if (line <= 0) return null;
    final wallet = Money.fromWire(json['walletPaid']);
    if (wallet != null && wallet.currency != total.currency) return null;
    final rowsAgree =
        cash!.amountMinor + (wallet?.amountMinor ?? 0) + line ==
        total.amountMinor;
    return rowsAgree ? Money(line, total.currency) : null;
  }

  /// Reads the receipt; null when there is none yet (`receipt_not_ready`),
  /// on the mock transport, or on any failure (the local details stay).
  static Future<ServerReceipt?> load(String tripId, {ApiClient? api}) async {
    final client = api ?? AppScope.instance.api;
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
