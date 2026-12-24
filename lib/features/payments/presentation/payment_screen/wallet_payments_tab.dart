import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/presentation/cleaning_fee_entry.dart';
import 'package:movera_rider/features/cleaning_fee/presentation/cleaning_fee_page.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_screen_memory.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/card_refund_row.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_quiet_blocks.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_tab_header.dart';
import 'package:movera_rider/l10n/l10n.dart';
// D-3: Wallet & Payments opens Add Payment Method through this file.
export 'package:movera_rider/features/payments/presentation/add_card/add_payment_flow.dart';
// D-V: the hosts open the voucher sheet through this file.
export 'package:movera_rider/features/vouchers/presentation/voucher_sheet.dart'
    show openAppVoucherSheet;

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
    this.cleaningFees,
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

  /// D-V: opens the voucher sheet; true when a code was credited.
  final Future<bool> Function()? onAddVoucher;
  final Widget? receipts;

  /// J23b (leading 18:34, Q87): the cleaning claims the server lists, at the
  /// top of the tab under the refunds (above the receipts). Null: the app's.
  final CleaningFeeRepository? cleaningFees;

  @override
  State<WalletPaymentsTab> createState() => _WalletPaymentsTabState();
}

class _WalletPaymentsTabState extends State<WalletPaymentsTab> {
  late final PaymentScreenController _controller =
      widget.controller ??
      appPaymentScreenController(
        flags: widget.flags,
        shownBalance: _balance,
        memory: appPaymentScreenMemory(),
      );
  late final PaymentScreenMemory? _memory = _controller.memory;
  List<RiderRefund> _cardRefunds = const [];
  late final Widget _receipts = widget.receipts ?? appReceiptsSection();

  late final CleaningFeeRepository _cleaningFees =
      widget.cleaningFees ?? AppScope.instance.cleaningFees;

  /// Raised after the page closes: the rows are read again.
  int _cleaningRead = 0;

  Future<void> _openCleaningFee(CleaningFeeClaim claim) async {
    await Navigator.of(context).push<CleaningFeeOutcome>(
      MaterialPageRoute(
        builder: (_) =>
            CleaningFeePage(claimId: claim.claimId, repository: _cleaningFees),
      ),
    );
    if (mounted) setState(() => _cleaningRead++);
  }

  /// Job C9: at the very first opening the tab is one quiet layout until
  /// the parts that set its layout (the refunds, the methods, the balance,
  /// the voucher and add rows) have answered, so nothing jumps; at most
  /// [_quietAtMost], then each part still unknown keeps a quiet block.
  static const _quietAtMost = Duration(seconds: 2);
  late bool _open = _memory == null || _memory.screen != null;
  late bool _refundsRead = _memory?.refunds != null;

  /// C9 privacy: the sign-in the refunds read began under (set in
  /// [initState]); its answer is not remembered after a sign-out.
  int? _signIn;
  Timer? _quietTimer;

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
    _signIn = _memory?.signIn;
    final known = _memory?.refunds;
    if (known != null) _cardRefunds = known.refunded;
    if (!_open) {
      _controller.addListener(_maybeOpen);
      _quietTimer = Timer(_quietAtMost, _openNow);
    }
    _controller.load();
  }

  void _maybeOpen() {
    if (_controller.layoutKnown && _refundsRead) _openNow();
  }

  void _openNow() {
    _quietTimer?.cancel();
    _controller.removeListener(_maybeOpen);
    if (!_open && mounted) setState(() => _open = true);
  }

  void _refundsAnswered(RefundRows? rows) {
    final memory = _memory;
    if (rows != null && memory != null && memory.signIn == _signIn) {
      memory.refunds = rows;
    }
    _refundsRead = true;
    if (!_open) _maybeOpen();
  }

  @override
  void dispose() {
    _quietTimer?.cancel();
    _controller.removeListener(_maybeOpen);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant WalletPaymentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _controller.load();
  }

  /// The host's action; when it changed something the tab reads again.
  VoidCallback? _reloading(Future<bool> Function()? action) {
    if (action == null) return null;
    return () async {
      if (await action() && mounted) _controller.load();
    };
  }

  @override
  Widget build(BuildContext context) {
    final header = WalletTabHeader(
      title: context.l10n.paymentsTabTitle,
      subtitle: context.l10n.paymentsTabSubtitle,
    );
    final body = PaymentMethodsBody(
      key: const ValueKey('wallet-payments-tab'),
      controller: _controller,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
      // Job 13 (owner 2026-12-22): a card refund is a row under Movera
      // credit, once Stripe has sent it.
      refunds: [
        for (final refund in _cardRefunds)
          CardRefundRow(
            key: ValueKey('refund-card-${refund.refundId}'),
            amount: refund.cardAmount,
            loweredDebt: refund.loweredDebt,
            methodName: refund.paidWithName,
          ),
      ],
      // Wave 2 (e, picture e-payments-tab): the heading on top.
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          const SizedBox(height: 24),
          RefundsWaitingCard(
            repository: widget.refunds,
            refreshToken: widget.refreshToken,
            onChanged: _controller.load,
            initial: _memory?.refunds,
            onRead: _memory == null ? null : _refundsAnswered,
            onCardRefunds: (refunds) => setState(() => _cardRefunds = refunds),
          ),
          CleaningFeeEntry(
            key: ValueKey('cleaning-fee-entry-$_cleaningRead'),
            repository: _cleaningFees,
            onOpen: _openCleaningFee,
          ),
        ],
      ),
      receipts: _receipts,
      walletFirst: widget.walletFirst,
      onWalletFirstChanged: widget.onWalletFirstChanged,
      onAddPaymentMethod: _reloading(widget.onAddPaymentMethod),
      onAddVoucher: _reloading(widget.onAddVoucher),
    );
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: _memory == null
          ? body
          // C9: the body is built (its reads run) while the quiet layout
          // shows; the same place in the tree, so nothing reads twice.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Visibility(visible: _open, maintainState: true, child: body),
                if (!_open)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        header,
                        const SizedBox(height: 24),
                        PaymentQuietLayout(
                          business: _controller.businessAllowed,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
