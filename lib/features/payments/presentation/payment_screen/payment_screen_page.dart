import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/business_receipts/presentation/receipts_section.dart';
import 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
export 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
// D-3: the hosts open Add Payment Method through this file.
export 'package:movera_rider/features/payments/presentation/add_card/add_payment_flow.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The Receipts section (D-5) as the Payment screens mount it.
Widget appReceiptsSection() =>
    ReceiptsSection(controller: appReceiptsController());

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
  });

  final PaymentScreenController controller;
  final bool walletFirst;
  final ValueChanged<bool>? onWalletFirstChanged;

  /// D-3: opens Add Payment Method; true when a card was added or removed
  /// (the list is read again). Null = no "+ Add payment method".
  final Future<bool> Function()? onAddPaymentMethod;
  final VoidCallback? onAddVoucher;
  final Widget? receipts;

  /// Opens the page; answers the selected brand when it closes (null when
  /// nothing is selected).
  static Future<String?> open(
    BuildContext context, {
    required PaymentScreenController controller,
    bool walletFirst = true,
    ValueChanged<bool>? onWalletFirstChanged,
    Future<bool> Function()? onAddPaymentMethod,
    Widget? receipts,
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => PaymentScreenPage(
          controller: controller,
          walletFirst: walletFirst,
          onWalletFirstChanged: onWalletFirstChanged,
          onAddPaymentMethod: onAddPaymentMethod,
          receipts: receipts,
        ),
      ),
    );
  }

  @override
  State<PaymentScreenPage> createState() => _PaymentScreenPageState();
}

class _PaymentScreenPageState extends State<PaymentScreenPage> {
  late bool _walletFirst = widget.walletFirst;

  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  /// The ride sheet answers only a tap or a profile switch; a plain close
  /// leaves the ride's method as it was (Fable D-2 fault 1).
  void _close() => Navigator.of(context).pop(widget.controller.rideAnswer);

  VoidCallback? get _addPaymentMethod {
    final add = widget.onAddPaymentMethod;
    if (add == null) return null;
    return () async {
      if (await add() && mounted) widget.controller.load();
    };
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.onWalletFirstChanged;
    return PopScope<String>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        key: const ValueKey('payment-screen-page'),
        backgroundColor: Colors.white,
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
                  style: paymentText(34, weight: FontWeight.w600),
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
                onAddPaymentMethod: _addPaymentMethod,
                onAddVoucher: widget.onAddVoucher,
                receipts: widget.receipts,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
