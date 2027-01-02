import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_rows.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/app/theme/app_font.dart';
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
    this.amountUnknown = false,
    this.showHeading = true,
    this.openDebtRows = const [],
    this.paidDebtRows = const [],
    this.walletTab = false,
    this.refunds = const [],
    this.first,
  });

  /// A row over the balance, in the same card (the profile that pays).
  final Widget? first;

  /// Job 13 (owner 2026-12-22): the card refund rows, under the credit line
  /// and above "Add voucher code" (not on the Wallet tab).
  final List<Widget> refunds;

  /// Wave 2 (e): false on the Wallet tab (its "MOVERA BALANCE" label is
  /// outside the card).
  final bool showHeading;

  /// Wave 2 (e, pictures e-wallet-2 / e-wallet-3): the card debt rows,
  /// built by the Wallet tab (deferred library) and passed in, so this
  /// main-bundle file does not import them. [openDebtRows] (an unpaid
  /// debt) take the credit line's place (e-wallet-2); [paidDebtRows] sit
  /// under the credit line and its switch (e-wallet-3).
  final List<Widget> openDebtRows;
  final List<Widget> paidDebtRows;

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

  /// Job C9: the amount is not known yet: a quiet block in its place (no
  /// "0,00 kr" that is then changed). Not on the Wallet tab.
  final bool amountUnknown;

  static const _mark = RiderFlatIcon(RiderFlatMark.credit);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = balance ?? const Money(0);
    final owes = money.amountMinor < 0;
    final positive = money.amountMinor > 0;
    final on = positive && walletFirst;
    // Large text (job C4, session A 21:05): the amount never breaks before
    // "kr" (non-breaking spaces), at every text size.
    const amount = formatMoneyFull;
    final shown = owes
        ? amount(Money(-money.amountMinor, money.currency))
        : amount(money);
    final title = owes
        ? l10n.walletYouOwe(shown)
        : l10n.moveraCreditAmount(shown);
    final change = onWalletFirstChanged;
    final switchWidget = change == null
        ? null
        : Switch.adaptive(
            key: const ValueKey('movera-balance-switch'),
            value: on,
            onChanged: positive ? change : null,
            activeThumbColor: Colors.white,
            activeTrackColor: RiderLook.blue,
            inactiveTrackColor: positive
                ? RiderCalmLook.switchOff
                : _switchOffDimmed,
          );
    if (walletTab) {
      return _walletTabBody(context, title, shown, switchWidget);
    }
    return RiderCalmRows(
      key: const ValueKey('movera-balance-section'),
      children: [
        ?first,
        RiderCalmRow(
          leading: _mark,
          // The iPhone's switch has 5 points of its own beside it.
          end: switchWidget == null ? 15 : 10,
          trailing: switchWidget,
          children: [
            if (showHeading)
              Text(l10n.moveraBalance, style: RiderCalmLook.title),
            if (amountUnknown)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 1),
                child: _QuietAmount(),
              )
            else
              _creditLine(context, title, shown, RiderCalmLook.subtitle),
            if (on && paidWith != null && change != null)
              Text(
                l10n.usedFirstRestPaidWith(paidWith!),
                key: const ValueKey('movera-used-first'),
                style: RiderCalmLook.subtitle,
              ),
          ],
        ),
        ...refunds,
        if (onAddVoucher != null)
          RiderCalmRow.link(
            key: const ValueKey('movera-add-voucher'),
            leading: const RiderFlatIcon(RiderFlatMark.plus),
            title: l10n.addVoucherCode,
            onTap: onAddVoucher,
          ),
      ],
    );
  }

  /// The switch of a credit of 0 is drawn at half strength by the system:
  /// this is the grey of [RiderCalmLook.switchOff] after that.
  static const _switchOffDimmed = Color(0xFFCDCFD5);

  /// Wave 2 (e, pictures e-wallet-1..3): the Wallet tab card. A card debt
  /// row takes the credit line's place (e-wallet-2); the balance is the
  /// one given, never computed here.
  /// The credit line ("Movera credit: 50,00 kr", "You owe 35,00 kr").
  /// Large text (job C7 (d)): from text 1.6 the amount is one piece that
  /// never breaks, not even inside "kr"; if it is wider than the line it is
  /// made a little smaller inside its own line (a price is never broken,
  /// session A 15:05). Below 1.6 the line is exactly as before.
  static Widget _creditLine(
    BuildContext context,
    String title,
    String shown,
    TextStyle style,
  ) {
    const key = ValueKey('movera-credit-line');
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    if (!large || !title.endsWith(shown)) {
      return Text(title, key: key, style: style);
    }
    final words = title.substring(0, title.length - shown.length);
    // Flutter already scales a WidgetSpan's child by the text size (H,
    // 19:28): the amount is laid out unscaled, and its width limit is in
    // those unscaled points, so on the screen it is the size of its words
    // and never wider than the line.
    final scaler = MediaQuery.textScalerOf(context);
    final fontSize = style.fontSize ?? 14;
    final factor = scaler.scale(fontSize) / fontSize;
    return LayoutBuilder(
      builder: (context, box) => Text.rich(
        key: key,
        TextSpan(
          children: [
            TextSpan(text: words),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth / factor),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    shown,
                    maxLines: 1,
                    style: style,
                    textScaler: TextScaler.noScaling,
                  ),
                ),
              ),
            ),
          ],
        ),
        style: style,
      ),
    );
  }

  Widget _walletTabBody(
    BuildContext context,
    String title,
    String shown,
    Widget? switchWidget,
  ) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('movera-balance-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RiderCalmRows(
          children: [
            // The mark stands beside the first line.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(
                  width: RiderCalmLook.lead,
                  height: RiderCalmLook.rowHeight,
                  child: Center(child: _mark),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: switchWidget == null ? 15 : 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (openDebtRows.isEmpty) ...[
                          const SizedBox(height: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: RiderCalmLook.rowHeight - 12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _creditLine(
                                    context,
                                    title,
                                    shown,
                                    RiderCalmLook.title,
                                  ),
                                ),
                                ?switchWidget,
                              ],
                            ),
                          ),
                          ...paidDebtRows,
                        ] else ...[
                          const SizedBox(height: 12),
                          ...openDebtRows,
                        ],
                        _smallLines(l10n),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (onAddVoucher != null)
              RiderCalmRow.link(
                key: const ValueKey('movera-add-voucher'),
                leading: const RiderFlatIcon(RiderFlatMark.plus),
                title: l10n.addVoucherCode,
                onTap: onAddVoucher,
              ),
          ],
        ),
      ],
    );
  }

  static final _small = moveraFont(
    fontSize: 12.3,
    height: 16 / 12.3,
    letterSpacing: 0,
    color: RiderCalmLook.grey,
  );

  /// "Used first", and the small white gift with its words.
  static Widget _smallLines(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 1),
      Text(
        l10n.usedFirstYourMethod,
        key: const ValueKey('movera-used-first'),
        style: _small.copyWith(fontWeight: FontWeight.w500),
      ),
      const SizedBox(key: ValueKey('movera-gift-spacer'), height: 6),
      Text.rich(
        key: const ValueKey('movera-gift-hint'),
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Image.asset(
                  'assets/images/wallet_gift.png',
                  width: 15,
                  height: 15,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            TextSpan(text: l10n.walletGiftHint),
          ],
        ),
        style: _small,
      ),
      const SizedBox(height: 12),
    ],
  );
}

class _QuietAmount extends StatelessWidget {
  const _QuietAmount();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('movera-balance-quiet'),
    height: 16,
    width: 150,
    decoration: BoxDecoration(
      color: RiderLook.cardLine,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}
