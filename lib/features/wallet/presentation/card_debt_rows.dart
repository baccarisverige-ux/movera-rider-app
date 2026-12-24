import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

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

  /// Fable (P2 constraint): saved cards only through SavedCardsController;
  /// read once here so a rider with none sees the plain line, not a button.
  late final SavedCardsController _cards =
      widget.savedCards ?? AppScope.instance.savedCards;

  @override
  void initState() {
    super.initState();
    _cards.addListener(_cardsChanged);
    if (!_cards.isLoaded) _cards.load();
  }

  @override
  void dispose() {
    _cards.removeListener(_cardsChanged);
    super.dispose();
  }

  void _cardsChanged() {
    if (mounted) setState(() {});
  }

  CardDebtPayer get _payer =>
      widget.payer ?? CardDebtPayer.forApi(AppScope.instance.api);

  static TextStyle _style(
    double size, {
    FontWeight weight = FontWeight.w500,
    double alpha = 1,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: Colors.white.withValues(alpha: alpha),
  );

  Future<void> _payNow(CardDebt debt) async {
    if (_running != null) return;
    // Double-tap safe: every Pay now is off from the first tap.
    setState(() => _running = debt.tripId);
    if (!_cards.isLoaded) await _cards.load();
    if (!mounted) return;
    final card = await chooseCardForDebt(context, _cards.usable());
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
      CardDebtPayCancelled() => null,
    };
    if (text == null) return;
    messenger?.showSnackBar(SnackBar(content: Text(text)));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasCard = _cards.usable().isNotEmpty;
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
                          // Wave 2 picture d-1: "Unpaid: X", red while it can be paid.
                          Text(
                            context.l10n.cardDebtUnpaidAmount(
                              formatMoney(debt.amount),
                            ),
                            style: _style(13, weight: FontWeight.w600).copyWith(
                              color: debt.payable
                                  ? const Color(0xFFFF8A80)
                                  : null,
                            ),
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
                          // No saved card: a plain line, no button (Fable; debtWallet.texts.payNowNoCard).
                          if (debt.payable && !hasCard)
                            Text(
                              l10n.cardDebtPayNowNoCard,
                              key: ValueKey('card-debt-no-card-${debt.tripId}'),
                              style: _style(
                                11,
                                weight: FontWeight.w400,
                                alpha: 0.72,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (debt.payable && hasCard) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        key: ValueKey('card-debt-pay-${debt.tripId}'),
                        onPressed: _running == null
                            ? () => _payNow(debt)
                            : null,
                        style: TextButton.styleFrom(
                          // d-1: the 32 px pill (light on the dark tab).
                          backgroundColor: Colors.white,
                          foregroundColor: RiderLook.ink,
                          disabledBackgroundColor: Colors.white.withValues(
                            alpha: 0.5,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          minimumSize: const Size(0, 32),
                          fixedSize: const Size.fromHeight(32),
                          shape: const StadiumBorder(),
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
                                style: moveraFont(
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
    builder: (sheet) => RiderSheetGround(
      child: SafeArea(
        child: Column(
          key: const ValueKey('card-debt-method-chooser'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                l10n.paymentMethod,
                style: moveraFont(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: RiderLook.ink,
                ),
              ),
            ),
            for (final card in cards)
              ListTile(
                key: ValueKey('card-debt-method-${card.id}'),
                leading: RiderSmallDrawing(
                  RiderSticker.card.asset,
                  size: 34,
                  room: 24,
                ),
                title: Text(
                  '${card.brand.toUpperCase()} •••• ${card.last4}',
                  style: moveraFont(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: RiderLook.ink,
                  ),
                ),
                onTap: () => Navigator.of(sheet).pop(card),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}
