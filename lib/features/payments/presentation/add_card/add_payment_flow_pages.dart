import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/application/add_card_wiring.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_method_page.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';

/// Payment screens D-3 (loaded on first use, add_payment_flow.dart): "+ Add
/// payment method" of both hosts (the Payment
/// sheet and Wallet & Payments): Add Payment Method → Cc → Add card, the
/// app's saved cards and legal pages. True when a card was added or removed
/// (the host reads its list again).
Future<bool> openAddPaymentMethodNow(BuildContext context) {
  return AddPaymentMethodPage.open(
    context,
    cards: appSavedCards(),
    openAddCard: (context) async =>
        await CardSetupPage.open(context, controller: appAddCardController()) !=
        null,
    openLegal: (context, kind) => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => AccountLegalPage(kind: kind)),
    ),
  );
}
