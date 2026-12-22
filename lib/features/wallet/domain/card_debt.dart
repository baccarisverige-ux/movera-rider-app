import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';

/// P3 (contract v0.18.228 `debtWallet`, openapi `CardDebt.status`): where a
/// card ride's unpaid amount stands. A status this app does not know is left
/// out (its row is not shown), never a crash.
enum CardDebtStatus { open, nextPayment, disputed, paid, waived }

CardDebtStatus? _statusOf(Object? raw) => switch (raw) {
  'open' => CardDebtStatus.open,
  'next_payment' => CardDebtStatus.nextPayment,
  'disputed' => CardDebtStatus.disputed,
  'paid' => CardDebtStatus.paid,
  'waived' => CardDebtStatus.waived,
  _ => null,
};

/// One card ride the card could not pay in full (openapi `CardDebt`), as the
/// server sent it (owner rule R2: the app never works money out). Design D1:
/// it is its own ledger, never a pay-in-car fee: it is never collected in
/// the car (Q15), never blocks booking (Q14), and is paid by the daily try,
/// the next ride paid in the app, Pay now, or Movera credit (W3).
class CardDebt {
  const CardDebt({
    required this.tripId,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.tries,
    this.maxTries,
    this.lastTryAt,
    this.lastResult,
    this.stopReason,
    this.paymentMethodLast4,
  });

  final String tripId;
  final Money amount;
  final CardDebtStatus status;

  /// When the debt was made: the ride's end ("Ride on {date}").
  final DateTime createdAt;
  final int? tries;
  final int? maxTries;
  final DateTime? lastTryAt;

  /// paid | declined | action_required, or null.
  final String? lastResult;

  /// max_tries, authentication_required / authentication_not_handled, or the
  /// Stripe code of a hard stop; null while the daily tries run.
  final String? stopReason;
  final String? paymentMethodLast4;

  /// Pay now is offered (and the debt counts in the shown balance) only for
  /// open and next_payment; a disputed debt is listed as text only.
  bool get payable =>
      status == CardDebtStatus.open || status == CardDebtStatus.nextPayment;

  /// The server still tries the card by the day: open, not stopped, tries
  /// left (contract `debtWallet.dailyRetry`; an admin can lower maxTries).
  /// `nextRetryAt` is never filled by the server, so it says nothing.
  bool get triedDaily {
    final (done, max) = (tries, maxTries);
    return status == CardDebtStatus.open &&
        stopReason == null &&
        (done == null || max == null || done < max);
  }

  static CardDebt? fromWire(Object? raw) {
    if (raw is! Map) return null;
    final tripId = raw['tripId'];
    final amount = Money.fromWire(raw['amount']);
    final status = _statusOf(raw['status']);
    final createdAt = WireTime.tryParse(raw['createdAt']);
    if (tripId is! String ||
        tripId.isEmpty ||
        amount == null ||
        status == null ||
        createdAt == null) {
      return null;
    }
    int? whole(Object? v) => v is int ? v : null;
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
    final last4 = raw['paymentMethodLast4'];
    return CardDebt(
      tripId: tripId,
      amount: amount,
      status: status,
      createdAt: createdAt,
      tries: whole(raw['tries']),
      maxTries: whole(raw['maxTries']),
      lastTryAt: WireTime.tryParse(raw['lastTryAt']),
      lastResult: text(raw['lastResult']),
      stopReason: text(raw['stopReason']),
      paymentMethodLast4:
          last4 is String && RegExp(r'^[0-9]{4}$').hasMatch(last4)
          ? last4
          : null,
    );
  }
}

/// `Wallet.cardDebt { total, debts[] }` of one currency (debtWallet
/// .shownBalance): how much of the shown balance is card debt, and for which
/// rides (oldest first, as sent). Absent on an older server or when the
/// currency has no open, next_payment or disputed card debt.
class WalletCardDebt {
  const WalletCardDebt({required this.total, required this.debts});

  /// Open + next_payment only (a disputed debt is not counted).
  final Money total;
  final List<CardDebt> debts;

  /// The rows with a Pay now button.
  List<CardDebt> get payableDebts => [
    for (final debt in debts)
      if (debt.payable) debt,
  ];

  /// Only [currency]'s card debt (never converted); anything else is none.
  static WalletCardDebt? fromWire(Object? raw, {required String currency}) {
    if (raw is! Map) return null;
    final total = Money.fromWire(raw['total']);
    if (total == null || total.currency != currency) return null;
    final list = raw['debts'];
    return WalletCardDebt(
      total: total,
      debts: [
        if (list is List)
          for (final item in list)
            if (CardDebt.fromWire(item) case final debt?
                when debt.amount.currency == currency)
              debt,
      ],
    );
  }
}

/// The REAL wallet balance from the shown one (debtWallet.shownBalance:
/// shown = real − card debt). "Use wallet balance first", the wallet split
/// and the fee debt (debtModel) read the real balance: a card debt is never
/// paid from a fare and is never an unpaid fee.
Money realBalanceOf(Money shown, WalletCardDebt? cardDebt) {
  if (cardDebt == null || cardDebt.total.currency != shown.currency) {
    return shown;
  }
  return Money(shown.amountMinor + cardDebt.total.amountMinor, shown.currency);
}

/// The SHOWN wallet balance of one currency (real − open card debts; may be
/// below 0) and its card debt (null when none or on an older server).
class WalletShown {
  const WalletShown(this.balance, this.cardDebt);

  final Money balance;
  final WalletCardDebt? cardDebt;
}

/// Owner W4b (debtWallet.nextRide, Q15): the quote's card debt is taken only
/// by a ride paid in the app by card (a saved card), Apple Pay or Google Pay;
/// pay in car and the wallet alone never take it.
Money? cardDebtForMethod(String? brand, Money? debt) {
  if (debt == null || brand == null) return null;
  final byCard =
      brand == 'card' ||
      brand.startsWith('card:') ||
      brand == 'apple' ||
      brand == 'apple_pay' ||
      brand == 'google' ||
      brand == 'google_pay';
  return byCard ? debt : null;
}
