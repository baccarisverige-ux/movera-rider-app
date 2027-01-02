import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_rows.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/movera_balance_section.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_quiet_blocks.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/paying_as_card.dart';
import 'package:movera_rider/l10n/l10n.dart';

const Color _ink = Color(0xFF111111);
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
    this.padding = const EdgeInsets.only(bottom: 30),
    this.headingTop = 16,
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

  /// Above and under; the cards keep their own sides.
  final EdgeInsets padding;

  /// The room over "Payment methods".
  final double headingTop;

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
              MoveraBalanceSection(
                // The profile's row stands over the balance in one card.
                first: c.businessAllowed
                    ? PayingAsCard(
                        business: c.business,
                        onSwitch: c.switchProfile,
                      )
                    : null,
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
              RiderCalmHeading(
                l10n.paymentMethods,
                top: headingTop,
                key: const ValueKey('payment-methods-heading'),
              ),
              _SavedLine(
                savedFor == null
                    ? null
                    : savedFor == RideProfileKind.business
                    ? l10n.savedDefaultBusiness
                    : l10n.savedDefaultPersonal,
              ),
              // D-3: only where a card can be added now (card off: none).
              if (c.rows.isNotEmpty ||
                  (onAddPaymentMethod != null && c.canAddCard))
                RiderCalmRows(
                  children: [
                    for (final row in c.rows) _row(context, row),
                    if (onAddPaymentMethod != null && c.canAddCard)
                      _addButton(context),
                  ],
                ),
              // Job C9: methods not known yet keep their room, quiet.
              if (c.rows.isEmpty && !c.loaded && c.balanceUnknownQuiet)
                for (var i = 0; i < 3; i++)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: PaymentQuietBlock(height: 48),
                  ),
              if (c.saveFailed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    l10n.saveFailed,
                    key: const ValueKey('payment-save-failed'),
                    style: paymentText(13.5, color: _red),
                  ),
                ),
            ],
          ),
        ),
        // Receipts keeps its own sides (D-5).
        if (receipts != null)
          // It fades with a switch of the profile (owner 2026-12-25).
          AnimatedSwitcher(
            duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
                ? Duration.zero
                : PayingAsCard.glide,
            layoutBuilder: (child, before) => Stack(
              alignment: Alignment.topCenter,
              children: [...before, ?child],
            ),
            child: c.business
                ? Padding(
                    key: const ValueKey('payment-receipts'),
                    padding: const EdgeInsets.only(top: 16),
                    child: receipts,
                  )
                : const SizedBox(width: double.infinity),
          ),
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
        const RiderFlatIcon(RiderFlatMark.cash),
        l10n.payCash,
        l10n.payInCarCashOrCard,
      ),
      PaymentRowKind.card when row.card == null => (
        const RiderStickerIcon(RiderSticker.card, size: 30),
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
    final titleStyle = muted
        ? RiderCalmLook.title.copyWith(color: RiderLook.muted)
        : RiderCalmLook.title;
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
          RiderCalmRow(
            leading: stacked
                ? null
                : Opacity(opacity: muted ? 0.45 : 1, child: leading),
            trailing: selected
                ? const RiderCalmCheck(key: ValueKey('payment-row-selected'))
                : null,
            children: [
              if (stacked) ...[
                const SizedBox(height: 8),
                Opacity(opacity: muted ? 0.45 : 1, child: leading),
                const SizedBox(height: 4),
              ],
              if (large)
                RiderWholeWords(title, style: titleStyle)
              else
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
              if (locked && lockedReason != null)
                Text(
                  lockedReason!,
                  key: ValueKey('payment-locked-${row.value.brand}'),
                  maxLines: 3,
                  style: RiderCalmLook.subtitle,
                )
              else if (row.comingSoon)
                Text(l10n.paymentComingSoon, style: RiderCalmLook.subtitle)
              else if (row.expired)
                Text(
                  l10n.cardExpiredUpdate,
                  key: ValueKey('payment-expired-${row.value.brand}'),
                  style: RiderCalmLook.subtitle.copyWith(color: _red),
                )
              else if (subtitle != null)
                Text(subtitle, maxLines: 2, style: RiderCalmLook.subtitle),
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

  /// "Add payment method", the last row of the card.
  Widget _addButton(BuildContext context) => RiderCalmRow.link(
    key: const ValueKey('payment-add-method'),
    leading: const RiderFlatIcon(RiderFlatMark.plus),
    title: context.l10n.addPaymentMethod,
    onTap: onAddPaymentMethod,
  );
}

/// "Saved as your default for ... rides". Once shown it keeps its room, so
/// the methods under it stand still when the profile is switched.
class _SavedLine extends StatefulWidget {
  const _SavedLine(this.text);

  final String? text;

  @override
  State<_SavedLine> createState() => _SavedLineState();
}

class _SavedLineState extends State<_SavedLine> {
  late String? _last = widget.text;

  @override
  void didUpdateWidget(_SavedLine old) {
    super.didUpdateWidget(old);
    _last = widget.text ?? _last;
  }

  @override
  Widget build(BuildContext context) {
    final last = _last;
    if (last == null) return const SizedBox.shrink();
    final style = paymentText(12.5, color: RiderLook.muted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: widget.text != null
          ? Text(
              last,
              key: const ValueKey('payment-saved-default'),
              style: style,
            )
          : ExcludeSemantics(
              child: Opacity(
                opacity: 0,
                child: RichText(
                  text: TextSpan(
                    text: last,
                    style: DefaultTextStyle.of(context).style.merge(style),
                  ),
                  textScaler: MediaQuery.textScalerOf(context),
                ),
              ),
            ),
    );
  }
}
