import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';

/// Job C9: what the Payments tab showed the last time, in this app run.
@immutable
class PaymentScreenSnapshot {
  const PaymentScreenSnapshot({
    required this.business,
    required this.rows,
    required this.selected,
    required this.balance,
    required this.balanceKnown,
    required this.canAddCard,
    required this.canAddVoucher,
  });

  final bool business;
  final List<PaymentRow> rows;
  final PaymentDefault? selected;
  final Money? balance;
  final bool balanceKnown;
  final bool canAddCard;
  final bool canAddVoucher;
}

/// Job C9 (owner 2026-12-22): what was known earlier in this app run for
/// THIS rider shows at once when the Payments tab opens again, and is then
/// corrected in place by the reads. Memory only, never stored.
///
/// Nothing of a rider is kept after a sign-out or another rider's sign-in:
/// the app's memory ([app]) is forgotten whenever the rider's saved cards
/// are forgotten (`SavedCardsController.clearLocal`, which the sign-out
/// wipe runs, also when another rider signs in).
class PaymentScreenMemory {
  PaymentScreenMemory({Listenable? forgetWhen, bool Function()? forgotten}) {
    if (forgetWhen != null && forgotten != null) {
      forgetWhen.addListener(() {
        if (forgotten()) forget();
      });
    }
  }

  /// Wired to the app's saved cards (see the wiring).
  static PaymentScreenMemory forCards(SavedCardsController cards) =>
      PaymentScreenMemory(forgetWhen: cards, forgotten: () => !cards.isLoaded);

  PaymentScreenSnapshot? screen;
  RefundRows? refunds;

  bool get isEmpty => screen == null && refunds == null;

  /// C9 privacy (L's NO, session A 21:43): raised by every [forget] (a
  /// sign-out, another rider's sign-in). A read notes it when it begins;
  /// its answer is shown and remembered only while it is unchanged, so an
  /// answer still on its way at a sign-out is dropped, also when the same
  /// rider signs in again.
  int get signIn => _signIn;
  int _signIn = 0;

  void forget() {
    _signIn++;
    screen = null;
    refunds = null;
  }
}
