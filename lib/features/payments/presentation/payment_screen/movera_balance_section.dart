import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/movera_credit_tile.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// Payment screens D-2 (pictures 1a / 4a): "Movera balance" with its
/// switch, the Movera credit row and "Add voucher code".
/// - Above 0: the switch as given; ON adds "Used first, the rest is paid
///   with `method`" under the credit.
/// - Exactly 0 (1a: "Movera credit: 0,00 kr"): the switch off and disabled
///   (there is nothing to use first).
/// - Below 0: "You owe X", the switch off and disabled, no "Used first"
///   (Fable D-2 balance ruling). The booking's own wallet-first value (J10,
///   locked on while owing) is not changed here.
/// [balance] is read through the screen's one getter; no money math here.
/// [onWalletFirstChanged] null: no switch at all (Wallet & Payments until
/// the owner decides). [onAddVoucher] null: no voucher row.
class MoveraBalanceSection extends StatelessWidget {
  const MoveraBalanceSection({
    super.key,
    required this.balance,
    required this.walletFirst,
    required this.onWalletFirstChanged,
    required this.paidWith,
    required this.onAddVoucher,
    this.showHeading = true,
    this.debts = const [],
    this.debtPayer,
    this.walletMethod,
    this.savedCardId,
    this.onDebtPaid,
    this.walletTab = false,
  });

  /// Wave 2 (e): false on the Wallet tab (its "MOVERA BALANCE" label is
  /// outside the card).
  final bool showHeading;

  /// Wave 2 (e, pictures e-wallet-2 / e-wallet-3): the card debts, each a
  /// [CardDebtBalanceRow] (builder D) above the credit line. Shown only
  /// with a [debtPayer].
  final List<CardDebt> debts;
  final CardDebtPayer? debtPayer;
  final String? walletMethod;
  final String? savedCardId;
  final VoidCallback? onDebtPaid;

  /// Wave 2 (e): the Wallet tab look: the switch sits on the credit line,
  /// "Used first, the rest is paid with your payment method" is always
  /// under it, and "Gift cards and refunds are added here" under the
  /// voucher row.
  final bool walletTab;

  final Money? balance;
  final bool walletFirst;
  final ValueChanged<bool>? onWalletFirstChanged;
  final String? paidWith;
  final VoidCallback? onAddVoucher;

  static const Color _ink = Color(0xFF111111);
  static const Color _grey = Color(0xFF6E6E73);
  static const Color _line = Color(0xFFE5E5EA);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = balance ?? const Money(0);
    final owes = money.amountMinor < 0;
    final positive = money.amountMinor > 0;
    final on = positive && walletFirst;
    final title = owes
        ? l10n.walletYouOwe(
            formatMoney(Money(-money.amountMinor, money.currency)),
          )
        : l10n.moveraCreditAmount(formatMoney(money));
    final change = onWalletFirstChanged;
    final payer = debtPayer;
    final switchWidget = change == null
        ? null
        : Switch.adaptive(
            key: const ValueKey('movera-balance-switch'),
            value: on,
            onChanged: positive ? change : null,
            activeTrackColor: _ink,
          );
    if (walletTab) {
      return _walletTabBody(context, title, switchWidget, payer);
    }
    return Column(
      key: const ValueKey('movera-balance-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading)
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.moveraBalance,
                  style: paymentText(18, weight: FontWeight.w600),
                ),
              ),
              ?switchWidget,
            ],
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            const MoveraCreditTile(),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    key: const ValueKey('movera-credit-line'),
                    style: paymentText(16.5),
                  ),
                  if (on && paidWith != null && change != null)
                    Text(
                      l10n.usedFirstRestPaidWith(paidWith!),
                      key: const ValueKey('movera-used-first'),
                      style: paymentText(14, color: _grey),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (onAddVoucher != null) ...[
          const Padding(
            padding: EdgeInsets.only(left: 46, top: 12),
            child: Divider(height: 1, thickness: 1, color: _line),
          ),
          InkWell(
            key: const ValueKey('movera-add-voucher'),
            onTap: onAddVoucher,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: [
                  const SizedBox(
                    width: 30,
                    child: Icon(Icons.add_rounded, size: 26, color: _ink),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(l10n.addVoucherCode, style: paymentText(16.5)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _voucherRow(BuildContext context) => InkWell(
    key: const ValueKey('movera-add-voucher'),
    onTap: onAddVoucher,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          const SizedBox(
            width: 30,
            child: Icon(Icons.add_rounded, size: 26, color: _ink),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              context.l10n.addVoucherCode,
              style: paymentText(16.5, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );

  /// Wave 2 (e, pictures e-wallet-1..3): the Wallet tab card. A card debt
  /// row takes the credit line's place (e-wallet-2); the balance is the
  /// one given, never computed here.
  Widget _walletTabBody(
    BuildContext context,
    String title,
    Widget? switchWidget,
    CardDebtPayer? payer,
  ) {
    final l10n = context.l10n;
    final rows = payer == null ? const <CardDebt>[] : debts;
    return Column(
      key: const ValueKey('movera-balance-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const MoveraCreditTile(),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rows.isEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            key: const ValueKey('movera-credit-line'),
                            style: paymentText(16.5, weight: FontWeight.w600),
                          ),
                        ),
                        ?switchWidget,
                      ],
                    )
                  else
                    for (final debt in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: CardDebtBalanceRow(
                          key: ValueKey('wallet-tab-debt-${debt.tripId}'),
                          debt: debt,
                          payer: payer!,
                          walletMethod: walletMethod,
                          savedCardId: savedCardId,
                          onPaid: onDebtPaid ?? () {},
                        ),
                      ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.usedFirstYourMethod,
                    key: const ValueKey('movera-used-first'),
                    style: paymentText(14, color: _grey),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (onAddVoucher != null) ...[
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: Divider(height: 1, thickness: 1, color: _line),
          ),
          _voucherRow(context),
        ],
        Text(
          l10n.walletGiftHint,
          key: const ValueKey('movera-gift-hint'),
          style: paymentText(14, color: _grey),
        ),
      ],
    );
  }
}
