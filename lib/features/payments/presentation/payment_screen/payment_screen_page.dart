import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/business_receipts/presentation/receipts_section.dart';
import 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
export 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
// D-3: the hosts open Add Payment Method through this file.
export 'package:movera_rider/features/payments/presentation/add_card/add_payment_flow.dart';
// D-V: the hosts open the voucher sheet through this file.
export 'package:movera_rider/features/vouchers/presentation/voucher_sheet.dart'
    show openAppVoucherSheet;
// D-4a: the booking (Choose a ride) reads the card refusals through this file.
export 'package:movera_rider/features/booking/application/card_booking_refusal.dart';
export 'package:movera_rider/features/payments/application/wallet_agreement_step.dart';
export 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
export 'package:movera_rider/features/payments/presentation/wallet_agreement_sheet.dart';
export 'package:movera_rider/features/payments/presentation/declined/card_attempts_blocked_dialog.dart';
export 'package:movera_rider/features/payments/presentation/declined/declined_sheet.dart'
    show DeclinedChoice;
import 'package:movera_rider/features/payments/presentation/card_hold_notice.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The Receipts section (D-5) as the Payment screens mount it.
Widget appReceiptsSection() =>
    ReceiptsSection(controller: appReceiptsController());

/// W2 switch Layer 2 (mock-up (a) v5): the page opened from a BOOKED ride's
/// Payment row. A tap moves the radio; "Confirm change" is enabled only on
/// a method other than [current]; [onConfirm] sends the switch (throws on
/// a refusal: [errorText] words it as a snackbar, null = nothing shown; the
/// ride keeps its method); after the green check the page closes and
/// answers the new brand. The button comes from [button] so the animated
/// button and the switch code load only with the switch (deferred; the
/// hosts build this with `ridePaymentConfirm`).
@immutable
class PaymentSwitchConfirm {
  const PaymentSwitchConfirm({
    required this.current,
    required this.onConfirm,
    required this.button,
    required this.errorText,
    this.cashLocked = false,
    this.debtLine,
    this.live,
    this.locksCash,
    this.holdFor,
  });

  /// The Confirm button: enabled, the press, phase busy, error, done.
  final Widget Function({
    required bool enabled,
    required Future<void> Function() onConfirm,
    required ValueChanged<bool> onBusy,
    required void Function(Object error) onError,
    required VoidCallback onDone,
  })
  button;

  /// The snackbar words of a refusal; null = show nothing (cancelled).
  final String? Function(Object error, AppLocalizations l10n) errorText;

  /// The ride's method now (an app brand: `cash`, `card:<pm>`, `apple`...).
  final String current;
  final Future<void> Function(String brand) onConfirm;

  /// A card / Apple Pay / Google Pay ride cannot go back to Pay in car
  /// (contract `cardPayments.methodLocked`).
  final bool cashLocked;

  /// What stands above Confirm for a picked method other than [current]: the
  /// unpaid card rides it takes along (contract `debtWallet.nextRide`).
  final Widget? Function(String brand)? debtLine;

  /// The ride's method as it changes while the page is open (another phone);
  /// null: it stays [current].
  final ValueListenable<String>? live;

  /// [cashLocked] for a method that came in from [live].
  final bool Function(String brand)? locksCash;

  /// The card hold the server names for this change, said before Confirm
  /// (contract `cardPayments.holdShown`); null: nothing is said.
  final Money? Function(String brand)? holdFor;
}

/// Payment screens D-2 (pictures 3a / 3b / 3c / 4a / Ac / Ad): "Payment" with
/// an X, opened from the category pay row. A tap selects a method (and saves
/// it as the profile's default); the X closes and answers the selected
/// method's brand, which Choose a ride selects as before.
class PaymentScreenPage extends StatefulWidget {
  const PaymentScreenPage({
    super.key,
    required this.controller,
    this.walletFirst = true,
    this.onWalletFirstChanged,
    this.onAddPaymentMethod,
    this.onAddVoucher,
    this.receipts,
    this.confirm,
  });

  final PaymentScreenController controller;

  /// Null = the Payment sheet as before; set = the booked ride's confirm
  /// mode ([PaymentSwitchConfirm]).
  final PaymentSwitchConfirm? confirm;
  final bool walletFirst;
  final ValueChanged<bool>? onWalletFirstChanged;

  /// D-3: opens Add Payment Method; true when a card was added or removed
  /// (the list is read again). Null = no "+ Add payment method".
  final Future<bool> Function()? onAddPaymentMethod;

  /// D-V: opens the voucher sheet; true when a code was credited (the
  /// credit line is read again). Null = no voucher row.
  final Future<bool> Function()? onAddVoucher;
  final Widget? receipts;

  /// Opens the page; answers the selected brand when it closes (null when
  /// nothing is selected).
  static Future<String?> open(
    BuildContext context, {
    required PaymentScreenController controller,
    bool walletFirst = true,
    ValueChanged<bool>? onWalletFirstChanged,
    Future<bool> Function()? onAddPaymentMethod,
    Future<bool> Function()? onAddVoucher,
    Widget? receipts,
    PaymentSwitchConfirm? confirm,
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => PaymentScreenPage(
          controller: controller,
          walletFirst: walletFirst,
          onWalletFirstChanged: onWalletFirstChanged,
          onAddPaymentMethod: onAddPaymentMethod,
          onAddVoucher: onAddVoucher,
          receipts: receipts,
          confirm: confirm,
        ),
      ),
    );
  }

  @override
  State<PaymentScreenPage> createState() => _PaymentScreenPageState();
}

class _PaymentScreenPageState extends State<PaymentScreenPage> {
  late bool _walletFirst = widget.walletFirst;
  late String? _picked = widget.confirm?.current;
  late String? _current = widget.confirm?.current;
  late bool _cashLocked = widget.confirm?.cashLocked ?? false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.confirm?.live?.addListener(_onLive);
    widget.controller.load();
  }

  @override
  void dispose() {
    widget.confirm?.live?.removeListener(_onLive);
    super.dispose();
  }

  /// The ride's method changed under the open page. While her own change is
  /// on its way this waits for its answer ([_switchFailed]).
  void _onLive() {
    if (!_busy && _takeLive()) _say(rideJustChangedMessage);
  }

  /// Shows the ride's method of now; true when it was another one.
  bool _takeLive() {
    final confirm = widget.confirm;
    final now = confirm?.live?.value;
    if (!mounted || now == null || now == _current) return false;
    setState(() {
      _current = _picked = now;
      _cashLocked = confirm!.locksCash?.call(now) ?? _cashLocked;
    });
    widget.controller.load();
    return true;
  }

  void _say(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('payment-switch-error'),
          content: Text(text),
        ),
      );
  }

  /// The ride sheet answers only a tap or a profile switch; a plain close
  /// leaves the ride's method as it was (Fable D-2 fault 1).
  /// Confirm mode: a plain close answers nothing; never while the switch is
  /// being sent.
  void _close() {
    if (_busy) return;
    Navigator.of(
      context,
    ).pop(widget.confirm == null ? widget.controller.rideAnswer : null);
  }

  void _switchFailed(Object error) {
    final confirm = widget.confirm;
    if (!mounted || confirm == null) return;
    if (_takeLive()) return _say(rideJustChangedMessage);
    final text = confirm.errorText(error, context.l10n);
    // The hold may be another one now: drawn again.
    setState(() {});
    if (text != null) _say(text);
  }

  Widget _confirmButton(PaymentSwitchConfirm confirm) {
    final picked = _picked;
    final changed = picked != null && picked != _current;
    final hold = changed ? confirm.holdFor?.call(picked) : null;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (changed) ?confirm.debtLine?.call(picked),
            if (hold != null)
              CardHoldNotice(hold: hold, style: paymentText(13)),
            confirm.button(
              enabled: changed,
              onConfirm: () => confirm.onConfirm(picked!),
              onBusy: (busy) => _busy = busy,
              onError: _switchFailed,
              onDone: () {
                if (mounted) Navigator.of(context).pop(picked);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// The host's action; when it changed something (a card added or removed,
  /// a code credited) the list and the credit line are read again.
  VoidCallback? _reloading(Future<bool> Function()? action) {
    if (action == null) return null;
    return () async {
      if (await action() && mounted) widget.controller.load();
    };
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.onWalletFirstChanged;
    final confirm = widget.confirm;
    return PopScope<String>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        key: const ValueKey('payment-screen-page'),
        backgroundColor: Colors.white,
        bottomNavigationBar: confirm == null ? null : _confirmButton(confirm),
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 0, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    key: const ValueKey('payment-screen-close'),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: _close,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Text(
                  context.l10n.navPayment,
                  style: paymentText(30, weight: FontWeight.w700),
                ),
              ),
              PaymentMethodsBody(
                controller: widget.controller,
                walletFirst: _walletFirst,
                onWalletFirstChanged: change == null
                    ? null
                    : (value) {
                        setState(() => _walletFirst = value);
                        change(value);
                      },
                onAddPaymentMethod: _reloading(widget.onAddPaymentMethod),
                onAddVoucher: _reloading(widget.onAddVoucher),
                receipts: widget.receipts,
                picked: confirm == null ? null : _picked,
                onPick: confirm == null
                    ? null
                    : (row) {
                        if (!_busy) setState(() => _picked = row.value.brand);
                      },
                lockedBrands: confirm != null && _cashLocked
                    ? const {'cash'}
                    : const {},
                lockedReason: confirm == null
                    ? null
                    : context.l10n.paymentSwitchLocked,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
