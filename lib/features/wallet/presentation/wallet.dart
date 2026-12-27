import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/features/payments/presentation/card_brand_label.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/zone_settings.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/features/wallet/application/top_up_message.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_balances_line.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_rows.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_balance_text.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_activity_scroll.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_history_section.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/movera_balance_section.dart';
import 'package:movera_rider/features/vouchers/application/voucher_wiring.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_tab_header.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_tab_switch.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

part 'wallet_screen.dart';

Future<void> showVoucherUnavailableSheet(BuildContext context) async {
  const ink = RiderLook.ink;
  const muted = Color(0xFF5C656C);

  await MoveraSheet.show<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          decoration: riderSheetGround().copyWith(
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const RiderStickerIcon(RiderSticker.document, size: 48),
              const SizedBox(height: 14),
              Text(
                context.l10n.vouchersNotYet,
                textAlign: TextAlign.center,
                style: moveraFont(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.vouchersNotYetBody,
                textAlign: TextAlign.center,
                style: moveraFont(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: muted,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// One destination for the wallet balance and ride payment preferences.
class WalletAndPaymentsScreen extends StatefulWidget {
  const WalletAndPaymentsScreen({super.key, this.initialTab = 0});

  /// 0 = wallet, 1 = payment preferences.
  final int initialTab;

  @override
  State<WalletAndPaymentsScreen> createState() =>
      _WalletAndPaymentsScreenState();
}

class _WalletAndPaymentsScreenState extends State<WalletAndPaymentsScreen>
    with SingleTickerProviderStateMixin {
  /// Large text (job C4): from this text scale the tabs stack (as the
  /// app's other large-text layouts, 1.6).
  static const _stackedTabsFrom = 1.6;

  /// Large text (job C4): a tab's text is never held under 2.0.
  static const _tabMaxTextScale = 2.0;

  late int _tab = widget.initialTab;

  /// The glide to [_tab] (owner 2026-12-27): 1 at rest.
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: WalletTabMove.glide,
    value: 1,
  );

  /// Where the white pill was when the glide began.
  late double _pillFrom = _tab.toDouble();

  double get _pill =>
      _pillFrom + (_tab - _pillFrom) * WalletTabMove.spring(_move.value);

  void _choose(int index) {
    if (index == _tab) return;
    final from = _pill;
    setState(() {
      if (index == 1) _paymentsVisits++;
      _pillFrom = from;
      _tab = index;
    });
    if (MoveraMotion.reduced(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  /// The tabs whose list is scrolled away from its top (job C8).
  final Set<int> _scrolled = {};

  bool _onListScroll(ScrollUpdateNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth != 0 || metrics.axis != Axis.vertical) {
      return false;
    }
    final scrolled = metrics.pixels > metrics.minScrollExtent + 0.5;
    if (scrolled != _scrolled.contains(_tab)) {
      setState(() => scrolled ? _scrolled.add(_tab) : _scrolled.remove(_tab));
    }
    return false;
  }

  /// FLOW-17: bumped each time Payments is shown, so it re-reads the
  /// balance a top-up on the Wallet tab just changed.
  int _paymentsVisits = 0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // Large text (job C4): from text 1.6 (the app's large text) the two
    // tabs sit one above the other, each the full width, so "Payments" is
    // whole. Below, side by side as before.
    final stacked = scale >= _stackedTabsFrom;
    final tabs = [(0, context.l10n.menuWallet), (1, context.l10n.payments)];
    Widget tab(int index, String title) {
      // One node for a screen reader: the tab and that it is the selected
      // one.
      final button = MergeSemantics(
        child: Semantics(
          selected: _tab == index,
          child: OutlinedButton(
            key: ValueKey('wallet-tab-$index'),
            onPressed: () => _choose(index),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(21),
              ),
              // The white pill is the track's own and glides under the
              // words; one above the other each tab paints itself.
              backgroundColor: stacked && _tab == index
                  ? Colors.white
                  : Colors.transparent,
              foregroundColor: Color.lerp(
                RiderLook.heading,
                RiderLook.ink,
                (index == 1 ? _pill : 1 - _pill).clamp(0.0, 1.0),
              ),
              side: stacked && _tab == index
                  ? const BorderSide(color: Color(0x2B323C55), width: .7)
                  : BorderSide.none,
              animationDuration: Duration.zero,
              // The app's button font (theme), 15 pt medium.
              textStyle: moveraFont(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                letterSpacing: 0,
              ),
            ),
            // Whole at 320 wide too: a long word gets a little smaller.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(title, maxLines: 1),
            ),
          ),
        ),
      );
      // Large text (job C4): a tab's text is held at 2.0, never under.
      return scale > _tabMaxTextScale
          ? MediaQuery.withClampedTextScaling(
              maxScaleFactor: _tabMaxTextScale,
              child: button,
            )
          : button;
    }

    // On Home's tab layer the arrow goes Home; from the menu (no scope)
    // it pops the page as before.
    final scope = RiderTabScope.maybeOf(context);
    void back() => scope != null ? scope.goHome() : Navigator.pop(context);
    final body = [
      // Payment screens D-tab, in the rider look: the light grey round
      // track; the selected tab is a white pill and fills its half; the
      // other one has no fill and no outline.
      // The track and the outlines are 42 pt (the pictures); each tab
      // keeps its 48 pt tap target (Material's padding around it).
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 19),
        child: AnimatedBuilder(
          animation: _move,
          builder: (context, _) => Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Center(
                  child: SizedBox(
                    height: stacked ? double.infinity : 42,
                    width: double.infinity,
                    child: WalletTabTrack(
                      place: stacked ? null : _pill,
                      at: _move.value,
                    ),
                  ),
                ),
              ),
              if (stacked)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, title) in tabs) tab(index, title),
                  ],
                )
              else
                Row(
                  children: [
                    for (final (index, title) in tabs)
                      Expanded(child: tab(index, title)),
                  ],
                ),
            ],
          ),
        ),
      ),
      Expanded(
        // Job C8 (session A 19:22): while a tab's list is scrolled,
        // its top 16 pt (32 at text 2.0 and up) fade into the white,
        // so the cut half of a line is not seen under the tabs.
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: _onListScroll,
          child: Stack(
            fit: StackFit.expand,
            children: [
              WalletTabPages(
                tab: _tab,
                at: _move,
                children: [
                  const WalletHome(embedded: true),
                  WalletScreen(embedded: true, refreshToken: _paymentsVisits),
                ],
              ),
              if (_scrolled.contains(_tab))
                Positioned(
                  key: const ValueKey('wallet-list-top-fade'),
                  top: 0,
                  left: 0,
                  right: 0,
                  // 16 pt at 1.0, growing with the text up to 2.0.
                  height: 16 * scale.clamp(1.0, 2.0),
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Color(0x00FFFFFF)],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
    // From the menu it is one of the inside pages: the fixed top (owner
    // 2026-12-24). The tab of the bottom bar keeps its own approved head.
    if (scope == null) {
      return RiderCardGround(
        color: RiderLook.clearCard,
        child: RiderFixedTopPage(
          title: context.l10n.walletAndPayments,
          backLabel: context.l10n.back,
          onBack: back,
          child: Padding(
            padding: EdgeInsets.only(top: RiderFixedTopPage.over(context) + 16),
            child: SafeArea(top: false, child: Column(children: body)),
          ),
        ),
      );
    }
    return RiderCardGround(
      color: RiderLook.clearCard,
      child: RiderPageFrame(
        backLabel: context.l10n.back,
        onBack: back,
        // White up to the top edge, as rider Home (owner 2026-12-27).
        sky: const RiderSky.white(59),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              // It stands over the tabs, so its text is held at 2.0 as theirs.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: _tabMaxTextScale,
                child: RiderPageHead(
                  title: context.l10n.walletAndPayments,
                  below: 8,
                ),
              ),
              ...body,
            ],
          ),
        ),
      ),
    );
  }
}

class WalletHome extends StatefulWidget {
  const WalletHome({
    super.key,
    this.wallet,
    this.history,
    this.embedded = false,
    this.debtPayer,
    this.vouchersAvailable,
    this.defaultCardId,
    this.savedCards,
    this.onChangePaymentMethod,
    this.walletMethod,
  });

  final WalletController? wallet;

  /// Wave 2 (e): Pay now on a card debt row; the app's without.
  final CardDebtPayer? debtPayer;

  /// Wave 2 (e): "Add voucher code" only where vouchers are on (D-V); the
  /// app's zone check without.
  final Future<bool> Function()? vouchersAvailable;

  /// Wave 2 (e): the rider's default card (Pay now without a phone
  /// wallet); the app's personal payment default without.
  final Future<String?> Function()? defaultCardId;

  /// The cards Pay now can use when the default is no card; null: the app's.
  final Future<List<SavedCard>> Function()? savedCards;

  /// Wave 2 (d-6 on the Wallet tab): "Change payment method" on the
  /// declined sheet; the app's Payment methods screen without.
  final Future<void> Function(BuildContext context)? onChangePaymentMethod;

  /// Wave 2 D-8 on the Wallet tab: `apple_pay` / `google_pay` when Pay now
  /// may use the phone wallet, else null; the app's check without.
  final Future<String?> Function()? walletMethod;

  /// BQ-V41: where the history is read (AppScope's: the server on live).
  final WalletHistorySource? history;
  final bool embedded;

  @override
  State<WalletHome> createState() => _WalletHomeState();
}

class _WalletHomeState extends State<WalletHome> {
  static const Color _ink = RiderLook.ink;
  static const Color _muted = Color(0xFF5C656C);
  static const Color _line = Color(0xFFE6E8E7);
  late final WalletController _baseWallet =
      widget.wallet ?? AppScope.instance.walletController;

  /// Q8: one balance per currency. The one shown is the rider's current
  /// zone's; the chips switch between the zones' currencies.
  String _currency = Money.defaultCurrency;
  WalletController get _wallet => _baseWallet.forCurrency(_currency);
  bool get _demoPayments => DemoFeatures.on;

  /// Demo top-up amounts in whole units of the shown currency.
  static const _topUpAmounts = <String, List<int>>{
    'SEK': [100, 200, 500],
    'EUR': [10, 20, 50],
    'TND': [30, 60, 150],
  };
  List<int> get _topUps => _topUpAmounts[_currency] ?? const [100, 200, 500];

  String _money(num major) =>
      formatMoney(Money.fromLegacyMajor(major, _currency));

  double _balance = 0;

  /// P3 (v0.18.228 debtWallet.shownBalance, owner W4a): the SHOWN balance
  /// ("You owe X" with a card debt) and its card debt rows; [_balance] stays
  /// the real one for every other use. Null: as [_balance] (no card debt).
  Money? _shown;
  WalletCardDebt? _cardDebt;

  /// Wave 2 (e): the Wallet tab's "used first" switch and voucher row.
  bool _walletFirst = false;
  bool _vouchers = false;
  String? _defaultCardId;
  List<SavedCard> _savedCards = const [];
  String? _walletMethod;
  bool _loading = true;
  bool _failed = false;
  bool _topUpBusy = false;

  /// A top-up whose result is unknown. Retrying the same amount reuses its
  /// idempotency key, so the retry can never become a second charge.
  ({String key, int amount})? _unconfirmedTopUp;

  @override
  void initState() {
    super.initState();
    _currency = _baseWallet.currency;
    _restore();
    _followCurrentZone();
    if (widget.embedded) _loadTabExtras();
  }

  /// Shows the balance of the zone the rider is in (last location fix).
  Future<void> _followCurrentZone() async {
    final zone = await currentRiderZone();
    if (!mounted || zone.currency == _currency || _topUpBusy) return;
    _switchCurrency(zone.currency);
  }

  void _switchCurrency(String currency) {
    if (currency == _currency || _topUpBusy) return;
    setState(() {
      _currency = currency;
      _unconfirmedTopUp = null;
    });
    _restore();
  }

  Widget _currencyChips() {
    // Audit 2026-11-01: one chip per currency (several French zones all
    // pay in EUR: it showed "EUR EUR EUR SEK"), the shown one always in
    // the list, and no chips at all when there is only one currency.
    final codes = <String>{
      for (final zone in RiderZones.all) zone.currency,
      _currency,
    }.toList();
    if (codes.length < 2) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      children: [
        for (final code in codes)
          Semantics(
            button: true,
            selected: code == _currency,
            label: context.l10n.balanceIn(code),
            excludeSemantics: true,
            child: InkWell(
              key: ValueKey('wallet-currency-$code'),
              onTap: () => _switchCurrency(code),
              borderRadius: BorderRadius.circular(99),
              // A 44 pt target around the small pill.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: code == _currency
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      code,
                      style: _style(
                        11,
                        weight: FontWeight.w700,
                        color: code == _currency ? _ink : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  TextStyle _style(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = _ink,
    double? height,
  }) {
    return moveraFont(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  Future<void> _restore() async {
    if (!mounted) return;
    if (!_loading || _failed) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    final currency = _currency;
    try {
      final shown = await _wallet.loadShown();
      final balance = realBalanceOf(shown.balance, shown.cardDebt).major;
      if (!mounted || currency != _currency) return;
      setState(() {
        _balance = balance;
        _shown = shown.cardDebt == null ? null : shown.balance;
        _cardDebt = shown.cardDebt;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || currency != _currency) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _topUp(int amount, String idempotencyKey) async {
    final outcome = await _wallet.topUp(
      previous: _balance,
      amount: amount.toDouble(),
      idempotencyKey: idempotencyKey,
    );
    _unconfirmedTopUp = outcome is TopUpUnconfirmed
        ? (key: idempotencyKey, amount: amount)
        : null;
    if (!mounted) return;
    if (outcome is TopUpCredited) {
      setState(() => _balance = outcome.balance);
      return;
    }
    final message = topUpMessage(outcome);
    if (message != null) MoveraToast.show(context, message);
  }

  Future<void> _openAddFunds() async {
    if (!_demoPayments || _topUpBusy) return;
    // After an unconfirmed top-up the same amount is offered again.
    final amounts = _topUps;
    int amount = _unconfirmedTopUp?.amount ?? amounts[1];
    final funded = await MoveraSheet.show<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.28),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                decoration: riderSheetGround().copyWith(
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _line,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      context.l10n.addFunds,
                      style: _style(20, weight: FontWeight.w700),
                    ),
                    // Audit M1: the simulated top-up is the demo's only.
                    if (_demoPayments) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.demoTopUpNote,
                        style: _style(
                          12,
                          weight: FontWeight.w400,
                          color: _muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (final value in amounts) ...[
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setSheetState(() => amount = value),
                              child: Container(
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: amount == value
                                      ? _ink
                                      : const Color(0xFFF4F5F4),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  _money(value),
                                  style: _style(
                                    13,
                                    weight: FontWeight.w600,
                                    color: amount == value
                                        ? Colors.white
                                        : _ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (value != amounts.last) const SizedBox(width: 8),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, true),
                        child: Text(context.l10n.simulateTopUp),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (funded != true || !mounted) return;
    // One key for the whole submit path, so a retry of this same intent
    // never creates a second charge. Retrying an unconfirmed top-up of the
    // same amount reuses that top-up's key for the same reason.
    final pending = _unconfirmedTopUp;
    final idempotencyKey = pending != null && pending.amount == amount
        ? pending.key
        : newIdempotencyKey('wallet');
    setState(() => _topUpBusy = true);
    try {
      await _topUp(amount, idempotencyKey);
    } finally {
      if (mounted) setState(() => _topUpBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Wave 2 (e, pictures e-wallet-1..3): the Wallet tab of Wallet &
    // Payments. The page opened alone keeps its earlier look.
    if (widget.embedded) return _walletTab(context);
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: PullEndRoom(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.embedded)
                  Row(
                    children: [
                      Semantics(
                        button: true,
                        label: context.l10n.back,
                        child: Material(
                          color: Colors.white,
                          shape: const CircleBorder(),
                          child: InkWell(
                            onTap: () => Navigator.pop(context),
                            customBorder: const CircleBorder(),
                            child: const SizedBox(
                              width: 42,
                              height: 42,
                              child: Icon(
                                Icons.arrow_back_rounded,
                                color: _ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          context.l10n.menuWallet,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _style(16, weight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 42),
                    ],
                  ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 196,
                  width: double.infinity,
                  child: Image.asset(
                    excludeFromSemantics: true,
                    'assets/images/wallet_rider_3d.webp',
                    fit: BoxFit.contain,
                    cacheHeight: 400,
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    // Page audit round 2: no "top up" heading while top-up is
                    // not available; the button below says why.
                    _demoPayments
                        ? context.l10n.addFundsToWallet
                        : context.l10n.walletHeadingNoTopUp,
                    textAlign: TextAlign.center,
                    style: _style(15, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    _demoPayments
                        ? context.l10n.topUpForRides
                        : context.l10n.walletSubtitleNoTopUp,
                    textAlign: TextAlign.center,
                    style: _style(12, color: _muted),
                  ),
                ),
                const SizedBox(height: 16),
                if (_failed)
                  MoveraEmptyState(
                    drawing: RiderPlainDrawing.warning.asset,
                    title: context.l10n.walletLoadFailed,
                    message: context.l10n.walletLoadFailedBody,
                    actionLabel: context.l10n.retry,
                    onAction: _restore,
                    compact: true,
                  )
                else if (_loading)
                  MoveraEmptyState(
                    drawing: RiderSticker.clock.asset,
                    title: context.l10n.loadingWallet,
                    message: context.l10n.checkingBalance,
                    compact: true,
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF11181D), Color(0xFF2D5878)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF11181D,
                          ).withValues(alpha: 0.28),
                          blurRadius: 28,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'MOVERA',
                              style: _style(
                                11,
                                weight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.7),
                              ).copyWith(letterSpacing: 2.2),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.contactless_rounded,
                              color: Colors.white.withValues(alpha: 0.86),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _currencyChips(),
                        const SizedBox(height: 2),
                        Text(
                          context.l10n.availableBalance,
                          style: _style(
                            12,
                            weight: FontWeight.w400,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          // rider-r5-14: exact, as Pay With shows it and as
                          // Select Ride compares it; rounding up claimed öre
                          // the wallet does not have. J10 (contract v0.18.84
                          // debtModel.riderWallet): below 0 it is a debt and
                          // reads "You owe X" (the server's balance).
                          // J10 tidy: from integer minor units, not the double.
                          walletBalanceText(
                            _shown ?? walletBalanceMoney(_balance, _currency),
                            youOwe: context.l10n.walletYouOwe,
                          ),
                          key: const ValueKey('wallet-balance'),
                          style: _style(
                            34,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        // P3 (owner W4a): the card debt rows, only with one.
                        if (_cardDebt case final cardDebt?)
                          CardDebtRows(cardDebt: cardDebt, onChanged: _restore),
                        // Fix job 6 (owner Q4 / "Turn it on"): every balance in
                        // its own currency, never a sum (only when 2 or more).
                        WalletBalancesLine(
                          key: ValueKey('balances-$_currency-$_balance'),
                          load: _wallet.loadBalances,
                          style: _style(
                            12,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                        const SizedBox(height: 22),
                        ButtonMinHeight(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: _demoPayments && !_topUpBusy
                                ? _openAddFunds
                                : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _ink,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _topUpBusy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    _demoPayments
                                        ? context.l10n.addFundsDemo
                                        : context.l10n.addFundsUnavailable,
                                    style: _style(14, weight: FontWeight.w700),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                Semantics(
                  enabled: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.confirmation_number_outlined,
                          color: _muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            context.l10n.vouchersUnavailable,
                            style: _style(14, color: _muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // BQ-V41 = BQ-V20: the server's wallet history (re-read
                // after a demo top-up changes the balance).
                if (_wallet.available) ...[
                  const SizedBox(height: 18),
                  WalletHistorySection(
                    key: ValueKey('wallet-history-$_balance'),
                    source: widget.history ?? AppScope.instance.walletHistory,
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  _demoPayments
                      ? context.l10n.demoTopUpsSimulated
                      : context.l10n.topUpsUnavailable,
                  style: _style(12.5, color: _muted, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
