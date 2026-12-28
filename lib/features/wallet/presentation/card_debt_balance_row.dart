import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/payments/presentation/declined/declined_sheet.dart';
import 'package:movera_rider/features/wallet/application/card_debt_method_choice.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/application/card_debt_wallet_pm.dart'
    deferred as wallet_pm;
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_rows.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// Wave 2 (d) Pay now, pictures d-1 / d-5 / d-6: one card debt as a row
/// INSIDE the "Movera balance" card (the card itself is builder E's).
///
/// Open / next_payment: red "Unpaid: {amount}", the grey reason line and the
/// black "Pay now" pill (32 px, dims while pressed or running). Disputed: the
/// contract's disputed text, no button. Paid (by the server, or by this tap):
/// green check + "Paid. Receipt sent.". No wallet on the phone and no saved
/// card: the contract's payNowNoCard line, no button.
///
/// Fixed signature (plan 2026-12-19 section 3, builder E builds against it).
class CardDebtBalanceRow extends StatefulWidget {
  const CardDebtBalanceRow({
    super.key,
    required this.debt,
    required this.payer,
    required this.walletMethod,
    required this.savedCardId,
    required this.onPaid,
    this.savedCardName,
    this.savedCards = const [],
    this.walletPm,
    this.onChangePaymentMethod,
  });

  final CardDebt debt;
  final CardDebtPayer payer;

  /// `apple_pay` | `google_pay` when the phone can pay with it, else null.
  final String? walletMethod;

  /// The saved card Pay now uses when there is no wallet, else null.
  final String? savedCardId;

  /// The rider's usable cards. Without a [savedCardId] (the default method
  /// is Pay in car, say) Pay now uses the one card, or asks which.
  final List<SavedCard> savedCards;

  /// After a paid answer, or the answer card_debt_not_open: the host reads
  /// the wallet again.
  final VoidCallback onPaid;

  /// "VISA •••• 4242" for the declined sheet; optional.
  final String? savedCardName;

  /// The Apple Pay / Google Pay pm source (W1's sheet); tests pass one built
  /// on a fake. Default: the app's sheet, loaded deferred.
  final CardDebtWalletPmSource? walletPm;

  /// Declined sheet (d-6) "Change payment method": the host opens its
  /// payment methods screen. Null: the sheet only closes.
  final VoidCallback? onChangePaymentMethod;

  @override
  State<CardDebtBalanceRow> createState() => _CardDebtBalanceRowState();
}

class _CardDebtBalanceRowState extends State<CardDebtBalanceRow> {
  bool _running = false;

  /// The rider is asked which card; nothing is sent yet.
  bool _choosing = false;
  bool _paid = false;

  static const Color _red = RiderPlain.red;
  static const Color _green = Color(0xFF2F8F55);
  static const Color _grey = RiderPlain.words;

  static TextStyle _text(
    double size, {
    Color color = RiderLook.ink,
    FontWeight weight = FontWeight.w400,
  }) => moveraFont(fontSize: size, fontWeight: weight, color: color);

  CardDebtMethod get _method => cardDebtMethodChoice(
    walletMethod: widget.walletMethod,
    savedCardId: widget.savedCardId ?? widget.savedCards.firstOrNull?.id,
  );

  Future<void> _payNow() async {
    if (_running || _choosing) return;
    var method = _method;
    if (method is CardDebtNoMethod) return;
    SavedCard? card;
    if (method is CardDebtSavedCard && widget.savedCardId == null) {
      _choosing = true;
      card = await chooseCardForDebt(context, widget.savedCards);
      _choosing = false;
      if (!mounted || card == null) return;
      method = CardDebtSavedCard(card.id);
    }
    // Double-tap safe: the pill is off from the first tap.
    setState(() => _running = true);
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await payCardDebtWith(
      widget.payer,
      widget.debt,
      method,
      walletPm: widget.walletPm ?? _appWalletPm,
    );
    if (!mounted) return;
    setState(() {
      _running = false;
      _paid = outcome is CardDebtPayPaid;
    });
    switch (outcome) {
      case CardDebtPayPaid():
        messenger?.showSnackBar(
          SnackBar(content: Text(cardDebtPaidText(widget.debt, l10n))),
        );
        widget.onPaid();
      case CardDebtPayCancelled():
        break;
      case CardDebtPayRefused(why: CardDebtPayRefusal.declined):
        await _showDeclined(method, card);
      case CardDebtPayRefused(why: CardDebtPayRefusal.notOpen):
        // C6 (row L-DEBT-ROW-STAYS): the debt is no longer open (paid or
        // waived elsewhere). Say so, and the host reads the wallet again,
        // so the row goes. Nothing is sent again.
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              cardDebtRefusalText(CardDebtPayRefusal.notOpen, l10n),
            ),
          ),
        );
        widget.onPaid();
      case CardDebtPayRefused(:final why):
        messenger?.showSnackBar(
          SnackBar(content: Text(cardDebtRefusalText(why, l10n))),
        );
    }
  }

  static Future<CardDebtWalletPm> _appWalletPm({
    required Money amount,
    required String label,
  }) async {
    await wallet_pm.loadLibrary();
    return wallet_pm.appWalletPm(amount: amount, label: label);
  }

  /// d-6: the payment screens' declined sheet, reused by call only.
  Future<void> _showDeclined(CardDebtMethod method, SavedCard? card) {
    final l10n = context.l10n;
    final name = switch (method) {
      CardDebtWallet(method: 'google_pay') => 'Google Pay',
      CardDebtWallet() => 'Apple Pay',
      _ when card != null => card.displayName,
      _ => widget.savedCardName ?? l10n.paymentMethod,
    };
    return MoveraSheet.show<DeclinedChoice>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheet) => DeclinedSheet(
        card: name,
        onChoice: (choice) => Navigator.of(sheet).pop(choice),
      ),
    ).then((choice) {
      if (choice == DeclinedChoice.changeMethod) {
        widget.onChangePaymentMethod?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final debt = widget.debt;
    final paid =
        _paid ||
        debt.status == CardDebtStatus.paid ||
        debt.status == CardDebtStatus.waived;
    if (paid) {
      return Row(
        key: ValueKey('card-debt-balance-paid-${debt.tripId}'),
        children: [
          const Icon(Icons.check_rounded, size: 16, color: _green),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              l10n.cardDebtPaidShort,
              style: _text(13, color: _green, weight: FontWeight.w500),
            ),
          ),
        ],
      );
    }
    final hasMethod = _method is! CardDebtNoMethod;
    final reason = !debt.payable
        ? l10n.cardDebtDisputed
        : hasMethod
        ? cardDebtReasonText(debt, l10n)
        : l10n.cardDebtPayNowNoCard;
    return Column(
      key: ValueKey('card-debt-balance-row-${debt.tripId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.cardDebtUnpaidAmount(formatMoney(debt.amount)),
          style: _text(
            15,
            color: debt.payable ? _red : RiderLook.ink,
            weight: FontWeight.w500,
          ),
        ),
        if (reason != null) ...[
          const SizedBox(height: 2),
          Text(
            reason,
            key: ValueKey('card-debt-balance-reason-${debt.tripId}'),
            style: _text(13, color: _grey),
          ),
        ],
        if (debt.payable && hasMethod) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: _PayNowPill(
              key: ValueKey('card-debt-balance-pay-${debt.tripId}'),
              label: l10n.cardDebtPayNow,
              running: _running,
              onPressed: _running ? null : _payNow,
            ),
          ),
        ],
      ],
    );
  }
}

/// The black "Pay now" pill of d-1: 32 px high, dims while pressed (d-2).
class _PayNowPill extends StatefulWidget {
  const _PayNowPill({
    super.key,
    required this.label,
    required this.running,
    required this.onPressed,
  });

  final String label;
  final bool running;
  final VoidCallback? onPressed;

  @override
  State<_PayNowPill> createState() => _PayNowPillState();
}

class _PayNowPillState extends State<_PayNowPill> {
  bool _down = false;

  /// Large text (job C7): from this text scale the pill grows with its
  /// label instead of keeping 32 pt; below it nothing changes.
  static const _largeFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final dim = _down || widget.onPressed == null;
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeFrom;
    final pill = Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 120),
          opacity: dim ? 0.6 : 1,
          child: Container(
            height: large ? null : 32,
            constraints: large ? const BoxConstraints(minHeight: 32) : null,
            padding: large
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 6)
                : const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: RiderLook.ink,
              borderRadius: BorderRadius.circular(16),
            ),
            // Hug the label (d-1): a Row of its own width, centred upright.
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                widget.running
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : _label(
                        large,
                        Text(
                          widget.label,
                          maxLines: large ? 2 : null,
                          textAlign: large ? TextAlign.center : null,
                          style: moveraFont(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ),
    );
    // The label is held at 2.0 inside the pill (a button), never under.
    return large
        ? MediaQuery.withClampedTextScaling(maxScaleFactor: 2.0, child: pill)
        : pill;
  }

  /// From 1.6 the label may wrap inside the pill; below, as before.
  static Widget _label(bool large, Text text) {
    final label = ExcludeSemantics(child: text);
    return large ? Flexible(child: label) : label;
  }
}
