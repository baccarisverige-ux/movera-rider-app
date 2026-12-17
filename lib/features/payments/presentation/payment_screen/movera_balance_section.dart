import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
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
  });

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
    return Column(
      key: const ValueKey('movera-balance-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.moveraBalance,
                style: paymentText(18, weight: FontWeight.w600),
              ),
            ),
            if (change != null)
              Switch.adaptive(
                key: const ValueKey('movera-balance-switch'),
                value: on,
                onChanged: positive ? change : null,
                activeTrackColor: _ink,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const _CreditTile(),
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
}

/// The Movera credit tile ("M" / "credit"), Movera's own mark.
class _CreditTile extends StatelessWidget {
  const _CreditTile();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE3E5E8)),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(2),
      // A mark: it fits its tile at any text size.
      child: FittedBox(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('M', style: paymentText(12, weight: FontWeight.w600)),
            Text(
              context.l10n.moveraCreditTile,
              style: paymentText(5.5, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );
}
