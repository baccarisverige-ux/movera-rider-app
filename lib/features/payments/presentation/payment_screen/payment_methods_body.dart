import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/pay_in_car_icon.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/movera_balance_section.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_quiet_blocks.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/paying_as_card.dart';
import 'package:movera_rider/l10n/l10n.dart';

const Color _ink = Color(0xFF111111);
const Color _grey = Color(0xFF6E6E73);
const Color _line = Color(0xFFE5E5EA);
const Color _red = Color(0xFFD92D20);

TextStyle paymentText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _ink,
}) =>
    moveraFont(fontSize: size, fontWeight: weight, color: color, height: 1.25);

/// The section heading of the Payment screens ("Payment methods",
/// "Receipts", Fable: the SAME style): ReceiptsSection's title style.
TextStyle get paymentSectionHeading => paymentText(20, weight: FontWeight.w700);

/// Payment screens D-2 (owner pictures 1a/1b/1i/2i/1l/2l, 3a/3b/3c/4a/Ac/Ad,
/// receipts 9a–9g): the ONE body of the "Payment" sheet (from the category
/// pay row) and of the Payments tab of Wallet & Payments.
/// - [onAddPaymentMethod] / [onAddVoucher]: null = that row is not shown
///   (no dead button; the Add page comes in D-3, the voucher screen waits
///   for the owner).
/// - [onWalletFirstChanged]: null = the Movera balance section shows the
///   credit line without the switch (Wallet & Payments until the owner
///   answers Q6); the category host drives the per-ride switch.
/// - [receipts]: shown at the bottom for Business only.
/// - [top]: shown above everything (the refund waiting card).
/// - [refunds]: the card refund rows under the Movera credit line (job 13);
///   none on the Payment sheet.
class PaymentMethodsBody extends StatelessWidget {
  const PaymentMethodsBody({
    super.key,
    required this.controller,
    this.walletFirst = false,
    this.onWalletFirstChanged,
    this.onAddPaymentMethod,
    this.onAddVoucher,
    this.receipts,
    this.top,
    this.refunds = const [],
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 30),
    this.picked,
    this.onPick,
    this.lockedBrands = const {},
    this.lockedReason,
  });

  final PaymentScreenController controller;
  final bool walletFirst;
  final ValueChanged<bool>? onWalletFirstChanged;
  final VoidCallback? onAddPaymentMethod;
  final VoidCallback? onAddVoucher;
  final Widget? receipts;
  final Widget? top;
  final List<Widget> refunds;
  final EdgeInsets padding;

  /// W2 switch confirm mode (booked ride): the brand the radio is on; null
  /// = the controller's selection (the Payment sheet as before).
  final String? picked;

  /// Confirm mode: a tap moves the radio only (no default saved); null = a
  /// tap selects and saves the default (as before).
  final ValueChanged<PaymentRow>? onPick;

  /// Confirm mode: brands shown at 50 % with [lockedReason], no tap (Pay in
  /// car on a card / wallet ride, contract `paymentSwitchLocked`).
  final Set<String> lockedBrands;
  final String? lockedReason;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final l10n = context.l10n;
    final c = controller;
    final savedFor = c.savedFor;
    return Column(
      key: const ValueKey('payment-methods-body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: padding.copyWith(bottom: 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ?top,
              if (c.businessAllowed) ...[
                PayingAsCard(business: c.business, onSwitch: c.switchProfile),
                const SizedBox(height: 21),
              ],
              MoveraBalanceSection(
                balance: c.balance,
                // Job C9: an amount not known yet is a quiet block.
                amountUnknown: !c.balanceKnown && c.balanceUnknownQuiet,
                walletFirst: walletFirst,
                onWalletFirstChanged: onWalletFirstChanged,
                refunds: refunds,
                paidWith: _methodName(context, c.selectedRow),
                // D-V: only where vouchers are on in this zone.
                onAddVoucher: c.canAddVoucher ? onAddVoucher : null,
              ),
              const SizedBox(height: 27),
              Text(
                l10n.paymentMethods,
                key: const ValueKey('payment-methods-heading'),
                style: paymentSectionHeading,
              ),
              if (savedFor != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    savedFor == RideProfileKind.business
                        ? l10n.savedDefaultBusiness
                        : l10n.savedDefaultPersonal,
                    key: const ValueKey('payment-saved-default'),
                    style: paymentText(12.5, color: _grey),
                  ),
                ),
              const SizedBox(height: 4),
              for (final row in c.rows) _row(context, row),
              // Job C9: methods not known yet keep their room, quiet.
              if (c.rows.isEmpty && !c.loaded && c.balanceUnknownQuiet)
                for (var i = 0; i < 3; i++)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: PaymentQuietBlock(height: 48),
                  ),
              if (c.saveFailed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    l10n.saveFailed,
                    key: const ValueKey('payment-save-failed'),
                    style: paymentText(13.5, color: _red),
                  ),
                ),
              // D-3: only where a card can be added now (card off: none).
              if (onAddPaymentMethod != null && c.canAddCard) ...[
                const SizedBox(height: 14),
                _addButton(context),
              ],
            ],
          ),
        ),
        // Receipts keeps its own 20 pt side padding (D-5).
        if (c.business && receipts != null) ...[
          const SizedBox(height: 34),
          receipts!,
        ],
        SizedBox(height: padding.bottom),
      ],
    );
  }

  static String? _methodName(BuildContext context, PaymentRow? row) {
    if (row == null) return null;
    return switch (row.kind) {
      PaymentRowKind.applePay => BrandMarkTile.nameOf('apple_pay'),
      PaymentRowKind.googlePay => BrandMarkTile.nameOf('google_pay'),
      PaymentRowKind.cash => context.l10n.payCash,
      PaymentRowKind.card => row.card?.displayName ?? context.l10n.payCard,
    };
  }

  Widget _row(BuildContext context, PaymentRow row) {
    final l10n = context.l10n;
    final picked = this.picked;
    final selected = picked != null
        ? row.value.brand == picked
        : controller.isSelected(row);
    final locked = lockedBrands.contains(row.value.brand);
    final pick = onPick;
    final (Widget leading, String title, String? subtitle) = switch (row.kind) {
      PaymentRowKind.applePay => (
        const BrandMarkTile('apple_pay'),
        BrandMarkTile.nameOf('apple_pay'),
        null,
      ),
      PaymentRowKind.googlePay => (
        const BrandMarkTile('google_pay'),
        BrandMarkTile.nameOf('google_pay'),
        null,
      ),
      PaymentRowKind.cash => (
        const PayInCarIcon(),
        l10n.payCash,
        l10n.payInCarCashOrCard,
      ),
      PaymentRowKind.card when row.card == null => (
        const SizedBox(
          width: 30,
          child: Icon(Icons.credit_card_rounded, size: 24, color: _ink),
        ),
        l10n.payCard,
        null,
      ),
      PaymentRowKind.card => (
        BrandMarkTile(row.card!.brand),
        row.card!.displayName,
        row.expired ? null : l10n.cardExpires(row.card!.expiryLabel),
      ),
    };
    final muted = row.comingSoon;
    final tappable = row.selectable && !locked;
    // Large text (job C3): above 1.0 a method's name wraps instead of
    // ending in "…", so a card keeps its last four digits. At 1.0 one line.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final large = scale > 1;
    // From text 1.6 (the app's large text) the logo sits above the name, so
    // the name has the row's whole width ("Mastercard" stays one word).
    final stacked = scale >= _stackedFrom;
    return Semantics(
      button: tappable,
      selected: selected,
      child: InkWell(
        key: ValueKey('payment-row-${row.value.brand}'),
        onTap: !tappable
            ? null
            : pick != null
            ? () => pick(row)
            : () => controller.select(row),
        child: _dimmed(
          locked,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                // 64 pt rows with the line (pictures 1a / 3a).
                constraints: const BoxConstraints(minHeight: 63),
                child: Row(
                  children: [
                    if (!stacked) ...[
                      Opacity(opacity: muted ? 0.45 : 1, child: leading),
                      const SizedBox(width: 16),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (stacked) ...[
                            const SizedBox(height: 8),
                            Opacity(opacity: muted ? 0.45 : 1, child: leading),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            title,
                            maxLines: large ? null : 1,
                            overflow: large ? null : TextOverflow.ellipsis,
                            style: paymentText(15, color: muted ? _grey : _ink),
                          ),
                          if (locked && lockedReason != null)
                            Text(
                              lockedReason!,
                              key: ValueKey(
                                'payment-locked-${row.value.brand}',
                              ),
                              maxLines: 3,
                              style: paymentText(12, color: _grey),
                            )
                          else if (row.comingSoon)
                            Text(
                              l10n.paymentComingSoon,
                              style: paymentText(12, color: _grey),
                            )
                          else if (row.expired)
                            Text(
                              l10n.cardExpiredUpdate,
                              key: ValueKey(
                                'payment-expired-${row.value.brand}',
                              ),
                              style: paymentText(12, color: _red),
                            )
                          else if (subtitle != null)
                            Text(
                              subtitle,
                              maxLines: 2,
                              style: paymentText(12, color: _grey),
                            ),
                        ],
                      ),
                    ),
                    if (selected)
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        key: ValueKey('payment-row-selected'),
                        size: 22,
                        color: _ink,
                      ),
                  ],
                ),
              ),
              // Every row has its line under it (pictures 1a / 3a).
              const Padding(
                padding: EdgeInsets.only(left: 46),
                child: Divider(height: 1, thickness: 1, color: _line),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Large text (job C3): from this text scale a row's logo sits above its
  /// name (as the app's other large-text layouts, 1.6).
  static const _stackedFrom = 1.6;

  /// A locked row at 50 %; other rows keep their tree as before.
  static Widget _dimmed(bool locked, Widget child) =>
      locked ? Opacity(opacity: 0.5, child: child) : child;

  /// Owner 2026-12-21: a plain row with "+", like "Add voucher code".
  Widget _addButton(BuildContext context) => InkWell(
    key: const ValueKey('payment-add-method'),
    onTap: onAddPaymentMethod,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 49),
      child: Row(
        children: [
          const SizedBox(
            width: 30,
            child: Icon(Icons.add_rounded, size: 22, color: _ink),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(context.l10n.addPaymentMethod, style: paymentText(15)),
          ),
        ],
      ),
    ),
  );
}
