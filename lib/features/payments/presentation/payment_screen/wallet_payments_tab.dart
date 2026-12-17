import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
// D-3: Wallet & Payments opens Add Payment Method through this file.
export 'package:movera_rider/features/payments/presentation/add_card/add_payment_flow.dart';

/// Payment screens D-2 (pictures 1a / 1b / 1i / 2i / 1l / 2l, 9d–9g): the
/// Payments tab of Wallet & Payments (opened from the Home tab bar). The
/// same body as the "Payment" screen. As it ships (Fable 2026-12-17): no
/// Movera balance switch until the owner answers (owner Q6: the switch is
/// per ride), no Add payment method until D-3, no voucher row until the
/// owner's picture. The refund waiting card (BQ-V39) stays on top.
class WalletPaymentsTab extends StatefulWidget {
  const WalletPaymentsTab({
    super.key,
    this.refunds,
    this.wallet,
    this.refreshToken = 0,
    this.flags = FeatureFlags.current,
    this.controller,
    this.walletFirst = false,
    this.onWalletFirstChanged,
    this.onAddPaymentMethod,
    this.onAddVoucher,
    this.receipts,
  });

  final RiderRefundsRepository? refunds;
  final WalletController? wallet;

  /// A new value reads everything again (FLOW-17).
  final int refreshToken;
  final FeatureFlags flags;

  /// Tests pass their own; the app's otherwise.
  final PaymentScreenController? controller;

  /// Null as the tab ships (see above); the goldens beside the owner's
  /// pictures pass them so the pictures can be compared.
  final bool walletFirst;
  final ValueChanged<bool>? onWalletFirstChanged;

  /// D-3: opens Add Payment Method; true when a card was added or removed.
  final Future<bool> Function()? onAddPaymentMethod;
  final VoidCallback? onAddVoucher;
  final Widget? receipts;

  @override
  State<WalletPaymentsTab> createState() => _WalletPaymentsTabState();
}

class _WalletPaymentsTabState extends State<WalletPaymentsTab> {
  late final PaymentScreenController _controller =
      widget.controller ??
      appPaymentScreenController(flags: widget.flags, shownBalance: _balance);
  late final Widget _receipts = widget.receipts ?? appReceiptsSection();

  Future<Money?> _balance() async {
    final zone = await currentRiderZone();
    final wallet = (widget.wallet ?? AppScope.instance.walletController)
        .forCurrency(zone.currency);
    return shownBalanceOf(
      balance: await wallet.loadBalance(),
      currency: zone.currency,
    );
  }

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant WalletPaymentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _controller.load();
  }

  VoidCallback? get _addPaymentMethod {
    final add = widget.onAddPaymentMethod;
    if (add == null) return null;
    return () async {
      if (await add() && mounted) _controller.load();
    };
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: PaymentMethodsBody(
        key: const ValueKey('wallet-payments-tab'),
        controller: _controller,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
        top: RefundsWaitingCard(
          repository: widget.refunds,
          refreshToken: widget.refreshToken,
          onChanged: _controller.load,
        ),
        receipts: _receipts,
        walletFirst: widget.walletFirst,
        onWalletFirstChanged: widget.onWalletFirstChanged,
        onAddPaymentMethod: _addPaymentMethod,
        onAddVoucher: widget.onAddVoucher,
      ),
    );
  }
}
