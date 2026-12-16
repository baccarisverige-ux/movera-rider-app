import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// P3 (owner W4a; contract v0.18.228 debtWallet.texts.walletRow / payNow,
/// errorTexts.card_debt_disputed): under the Wallet tab's "You owe X", one row
/// per card debt: "Ride on {date}", the amount and Pay now. A disputed debt
/// is text only. Shown only when the wallet has a card debt; nothing else in
/// the tab changes.
class CardDebtRows extends StatefulWidget {
  const CardDebtRows({
    super.key,
    required this.cardDebt,
    required this.onChanged,
    this.payer,
    this.savedCards,
  });

  final WalletCardDebt cardDebt;

  /// After a payment (or a refusal that changed it): the wallet reads again.
  final VoidCallback onChanged;

  /// Tests pass their own; the app's API client and Stripe otherwise.
  final CardDebtPayer? payer;
  final SavedCardsController? savedCards;

  @override
  State<CardDebtRows> createState() => _CardDebtRowsState();
}

class _CardDebtRowsState extends State<CardDebtRows> {
  /// One payment at a time: every Pay now is disabled while one runs.
  String? _running;

  CardDebtPayer get _payer =>
      widget.payer ?? CardDebtPayer.forApi(AppScope.instance.api);

  static TextStyle _style(
    double size, {
    FontWeight weight = FontWeight.w500,
    double alpha = 1,
  }) => GoogleFonts.poppins(
    fontSize: size,
    fontWeight: weight,
    color: Colors.white.withValues(alpha: alpha),
  );

  Future<void> _payNow(CardDebt debt) async {
    if (_running != null) return;
    // Double-tap safe: every Pay now is off from the first tap.
    setState(() => _running = debt.tripId);
    final cards = widget.savedCards ?? AppScope.instance.savedCards;
    if (!cards.isLoaded) await cards.load();
    if (!mounted) return;
    final card = await chooseCardForDebt(context, cards.usable());
    if (!mounted) return;
    if (card == null) {
      setState(() => _running = null);
      return;
    }
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await _payer.pay(debt, paymentMethodId: card.id);
    if (!mounted) return;
    setState(() => _running = null);
    final text = switch (outcome) {
      CardDebtPayPaid() => cardDebtPaidText(debt, l10n),
      CardDebtPayRefused(:final why) => cardDebtRefusalText(why, l10n),
    };
    messenger?.showSnackBar(SnackBar(content: Text(text)));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      key: const ValueKey('wallet-card-debts'),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final debt in widget.cardDebt.debts)
            if (debt.status != CardDebtStatus.paid &&
                debt.status != CardDebtStatus.waived)
              Padding(
                key: ValueKey('card-debt-row-${debt.tripId}'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.cardDebtWalletRow(cardDebtDate(debt)),
                            style: _style(13, weight: FontWeight.w600),
                          ),
                          if (!debt.payable)
                            Text(
                              l10n.cardDebtDisputed,
                              style: _style(
                                11,
                                weight: FontWeight.w400,
                                alpha: 0.72,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatMoney(debt.amount),
                      style: _style(13, weight: FontWeight.w600),
                    ),
                    if (debt.payable) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        key: ValueKey('card-debt-pay-${debt.tripId}'),
                        onPressed: _running == null
                            ? () => _payNow(debt)
                            : null,
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF111827),
                          disabledBackgroundColor: Colors.white.withValues(
                            alpha: 0.5,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: const Size(0, 32),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _running == debt.tripId
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                l10n.cardDebtPayNow,
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Fable Q2: the methods Pay now can really use on main are the saved cards
/// (Apple Pay / Google Pay come with the wallet-pay work). One card is used
/// at once; more cards: a small chooser in the wallet's tile look; none: the
/// app's existing "no payment method" text (main has no add-card screen).
Future<SavedCard?> chooseCardForDebt(
  BuildContext context,
  List<SavedCard> cards,
) async {
  final l10n = context.l10n;
  if (cards.isEmpty) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(l10n.noPaymentMethod)));
    return null;
  }
  if (cards.length == 1) return cards.single;
  return MoveraSheet.show<SavedCard>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        key: const ValueKey('card-debt-method-chooser'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              l10n.paymentMethod,
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final card in cards)
            ListTile(
              key: ValueKey('card-debt-method-${card.id}'),
              leading: const Icon(Icons.credit_card_rounded),
              title: Text(
                '${card.brand.toUpperCase()} •••• ${card.last4}',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => Navigator.of(sheet).pop(card),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
