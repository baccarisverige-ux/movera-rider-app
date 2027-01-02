part of 'wallet.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({
    super.key,
    this.embedded = false,
    this.refreshToken = 0,
    this.flags = FeatureFlags.current,
    this.wallet,
    this.refunds,
  });

  final bool embedded;

  /// BQ-V39: the rider's refunds (a waiting one shows a card on top); the
  /// app's without.
  final RiderRefundsRepository? refunds;

  /// The wallet to read and save payment settings with; the app's without.
  final WalletController? wallet;

  /// A new value re-reads the wallet balance (FLOW-17).
  final int refreshToken;
  final FeatureFlags flags;

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

/// How the Payments tab shows a contract payment method (v0.18.10, owner
/// G8 item 2).
enum WalletMethodState { hidden, comingSoon, available }

/// [method] on the Payments tab: hidden when the zone or the server does
/// not offer it, coming soon (greyed, never the default) when the server
/// does not take it yet. Without [options] (an older server) every zone
/// method is available, as before.
WalletMethodState walletMethodState(
  String method,
  List<String> zoneMethods,
  Map<String, String>? options,
) {
  if (!zoneMethods.contains(method)) return WalletMethodState.hidden;
  if (options == null) return WalletMethodState.available;
  return switch (options[method]) {
    'available' => WalletMethodState.available,
    'coming_soon' => WalletMethodState.comingSoon,
    _ => WalletMethodState.hidden,
  };
}

/// Payment screens D-2 (owner pictures 1a/1b/1i/2i/1l/2l): the Payments tab
/// shows the ONE Payment methods body (WalletPaymentsTab). The body it showed
/// before is kept, not mounted, in old_payments_tab.dart (Rule 21).
class _WalletScreenState extends State<WalletScreen> {
  static const Color _ink = Color(0xFF171C1F);
  static const Color _surface = Color(0xFFF4F5F4);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.embedded) _header(context),
            Expanded(
              child: WalletPaymentsTab(
                refunds: widget.refunds,
                wallet: widget.wallet,
                refreshToken: widget.refreshToken,
                flags: widget.flags,
                // D-3: Add Payment Method (shown only where card is on).
                onAddPaymentMethod: () => openAppAddPaymentMethod(context),
                // D-V: the voucher sheet (the row shows only where on).
                onAddVoucher: () => openAppVoucherSheet(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: context.l10n.back,
            child: Material(
              color: _surface,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: () => Navigator.pop(context),
                customBorder: const CircleBorder(),
                child: const SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(Icons.arrow_back_rounded, color: _ink, size: 22),
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              context.l10n.navPayment,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: moveraFont(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
          const SizedBox(width: 42),
        ],
      ),
    );
  }
}

// Payment screens D-2 (Fable ruling 2026-12-17, Rule 21): the Payments tab
// body as it was before the owner's Payment screens, kept unchanged and NOT
// mounted anywhere (as pay_with_page.dart). Only the class names changed
// (WalletScreen -> OldPaymentsTab).
class OldPaymentsTab extends StatefulWidget {
  const OldPaymentsTab({
    super.key,
    this.embedded = false,
    this.refreshToken = 0,
    this.flags = FeatureFlags.current,
    this.wallet,
    this.refunds,
  });

  final bool embedded;

  /// BQ-V39: the rider's refunds (a waiting one shows a card on top); the
  /// app's without.
  final RiderRefundsRepository? refunds;

  /// The wallet to read and save payment settings with; the app's without.
  final WalletController? wallet;

  /// A new value re-reads the wallet balance (FLOW-17).
  final int refreshToken;
  final FeatureFlags flags;

  @override
  State<OldPaymentsTab> createState() => _OldPaymentsTabState();
}

class _OldPaymentsTabState extends State<OldPaymentsTab> {
  static const Color _ink = Color(0xFF171C1F);
  static const Color _muted = Color(0xFF5C656C);
  static const Color _surface = Color(0xFFF4F5F4);
  static const Color _line = Color(0xFFE6E8E7);
  static const Color _accent = RiderLook.blueText;
  late final WalletController _homeWallet =
      widget.wallet ?? AppScope.instance.walletController;
  final SavedCardsController _cards = AppScope.instance.savedCards;

  /// Q7/Q8: the rider's current zone decides which wallet balance and
  /// which payment methods (its config's) are listed.
  String _currency = Money.defaultCurrency;

  /// Rule D: until the config arrives a live build lists pay in car only.
  List<String> _zoneMethods = UnservedPaymentMethods.current;
  WalletController get _wallet => _homeWallet.forCurrency(_currency);

  /// v0.18.10 `paymentOptions` (owner G8 item 2): null from an older
  /// server.
  Map<String, String>? _paymentOptions;
  bool _offers(String method) =>
      walletMethodState(method, _zoneMethods, _paymentOptions) !=
      WalletMethodState.hidden;

  /// On in admin but not taken by the server yet: shown "Kommer snart",
  /// never the default.
  bool _soon(String method) =>
      walletMethodState(method, _zoneMethods, _paymentOptions) ==
      WalletMethodState.comingSoon;

  Future<void> _loadZone() async {
    final zone = await currentRiderZone();
    List<String>? methods;
    Map<String, String>? options;
    try {
      final config = await AppScope.instance.riderConfig.forZone(zone.id);
      methods = config.paymentMethods;
      options = config.paymentOptions;
    } catch (_) {
      methods = null;
    }
    if (!mounted) return;
    setState(() {
      _currency = zone.currency;
      if (methods != null) _zoneMethods = methods;
      _paymentOptions = options;
    });
    await _reloadBalance();
  }

  bool _businessProfile = false;
  String _selectedMethod = 'cash';
  double _balance = 0;

  /// rider-fixrev3-5: bumped by every method or profile choice made on
  /// this screen, so a settings load that answers after a tap (the server
  /// default can take seconds in release) does not put the older value back.
  int _methodEdits = 0;
  int _profileEdits = 0;

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;
  List<Map<String, String>> _extraMethods = [];

  @override
  void initState() {
    super.initState();
    _cards.addListener(_cardsChanged);
    _restorePaymentSettings();
    _loadCards();
    _loadZone();
  }

  @override
  void didUpdateWidget(covariant OldPaymentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _reloadBalance();
  }

  Future<void> _reloadBalance() async {
    final currency = _currency;
    final balance = await _wallet.loadBalance();
    if (mounted && currency == _currency) setState(() => _balance = balance);
  }

  @override
  void dispose() {
    _cards.removeListener(_cardsChanged);
    super.dispose();
  }

  void _cardsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadCards() async {
    try {
      await _cards.load();
    } catch (error) {
      AppLog.warning('wallet.cards_load_failed', extra: {'error': '$error'});
    }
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

  Future<void> _restorePaymentSettings() async {
    final currency = _currency;
    final methodEdits = _methodEdits;
    final profileEdits = _profileEdits;
    final saved = await _wallet.loadPayments();
    final balance = await _wallet.loadBalance();
    if (!mounted) return;
    setState(() {
      if (currency == _currency) _balance = balance;
      if (methodEdits == _methodEdits) _selectedMethod = saved.defaultMethod;
      if (profileEdits == _profileEdits) _businessProfile = saved.business;
      _extraMethods = saved.extraMethods;
    });
  }

  Future<void> _savePaymentSettings() async {
    await _wallet.savePayments(
      WalletPaymentSettings(
        defaultMethod: _selectedMethod,
        business: _businessProfile,
        extraMethods: _extraMethods,
      ),
    );
  }

  void _selectMethod(String id) {
    _methodEdits++;
    setState(() => _selectedMethod = id);
    _savePaymentSettings();
  }

  void _selectProfile(bool business) {
    _profileEdits++;
    setState(() => _businessProfile = business);
    _wallet.saveBusiness(business);
  }

  /// "Remove this card?" then removes it; the default falls back to Pay in
  /// car when the removed card was the default.
  Future<void> _confirmRemoveCard(SavedCard card) async {
    final confirmed = await MoveraSheet.show<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.28),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            decoration: riderSheetGround().copyWith(
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: _brandMark(card.methodBrand)),
                const SizedBox(height: 14),
                Text(
                  context.l10n.removeCardQ(card.displayName),
                  textAlign: TextAlign.center,
                  style: _style(18, weight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.addAgainAnyTime,
                  textAlign: TextAlign.center,
                  style: _style(13, weight: FontWeight.w400, color: _muted),
                ),
                const SizedBox(height: 22),
                ButtonMinHeight(
                  height: 52,
                  child: FilledButton(
                    key: const ValueKey('wallet-remove-card-confirm'),
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: RiderLook.ink,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      context.l10n.removeCard,
                      style: _style(
                        15,
                        weight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                  child: Text(
                    context.l10n.keepCard,
                    style: _style(15, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (confirmed != true || !mounted) return;
    await _cards.remove(card.id);
    if (!mounted) return;
    if (_selectedMethod == card.methodBrand) _selectMethod('cash');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.embedded) _header(context),
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.howToPay,
                      style: _style(27, weight: FontWeight.w700, height: 1.18),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.l10n.chooseDefaultMethod,
                      style: _style(
                        11.5,
                        weight: FontWeight.w400,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 22),
                    // BQ-V39 (Q-M4): a refund that waits for the rider's
                    // choice of where it goes.
                    RefundsWaitingCard(
                      repository: widget.refunds,
                      refreshToken: widget.refreshToken,
                      onChanged: _reloadBalance,
                    ),
                    // FLOW-11: hidden until Business does something.
                    if (widget.flags.businessProfile) ...[
                      _profileSelector(),
                      const SizedBox(height: 25),
                    ] else
                      const SizedBox(height: 3),
                    _sectionLabel(context.l10n.paymentMethodsUpper),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: _line),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.035),
                            blurRadius: 22,
                            offset: const Offset(0, 9),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // Offered only when there is money in the wallet.
                          if (_balance > 0) ...[
                            _paymentTile(
                              id: 'wallet',
                              title: context.l10n.moveraWallet,
                              detail: context.l10n.payFromBalance,
                              brand: 'wallet',
                            ),
                            const Divider(
                              height: 1,
                              indent: 62,
                              endIndent: 16,
                              color: _line,
                            ),
                          ],
                          if (!_isAndroid && _offers('apple_pay'))
                            _paymentTile(
                              id: 'apple',
                              title: 'Apple Pay',
                              detail: context.l10n.paysWhenSearchStarts,
                              brand: 'apple',
                              comingSoon: _soon('apple_pay'),
                            ),
                          const Divider(
                            height: 1,
                            indent: 62,
                            endIndent: 16,
                            color: _line,
                          ),
                          if (_offers('cash'))
                            _paymentTile(
                              id: 'cash',
                              title: context.l10n.payCash,
                              detail: context.l10n.payDriverCash,
                              brand: 'cash',
                            ),
                          for (final method in _extraMethods) ...[
                            const Divider(
                              height: 1,
                              indent: 62,
                              endIndent: 16,
                              color: _line,
                            ),
                            _paymentTile(
                              id: method['id']!,
                              title: method['title']!,
                              detail: method['detail']!,
                              brand: method['id']!,
                            ),
                          ],
                          if (_soon('card')) ...[
                            const Divider(
                              height: 1,
                              indent: 62,
                              endIndent: 16,
                              color: _line,
                            ),
                            _paymentTile(
                              id: 'cards',
                              title: context.l10n.payCard,
                              detail: '',
                              brand: 'cards',
                              comingSoon: true,
                            ),
                          ],
                          for (final card
                              in _offers('card') && !_soon('card')
                                  ? _cards.list()
                                  : const <SavedCard>[]) ...[
                            const Divider(
                              height: 1,
                              indent: 62,
                              endIndent: 16,
                              color: _line,
                            ),
                            _paymentTile(
                              id: card.methodBrand,
                              title: card.displayName,
                              detail: context.l10n.cardExpires(
                                card.expiryLabel,
                              ),
                              brand: card.methodBrand,
                              onRemove: () => _confirmRemoveCard(card),
                            ),
                          ],
                          // Fable plan step 16 (owner order): no in-app
                          // Add card form; the demo lists one fixed fake
                          // saved card (DemoSavedCardsStore).
                        ],
                      ),
                    ),
                    const SizedBox(height: 25),
                    _sectionLabel(context.l10n.vouchersUpper),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Semantics(
                        enabled: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 15,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.confirmation_number_outlined,
                                color: _muted,
                                size: 21,
                              ),
                              const SizedBox(width: 17),
                              Expanded(
                                child: Text(
                                  context.l10n.vouchersUnavailable,
                                  style: _style(12, color: _muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          color: _muted,
                          size: 15,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            context.l10n.paymentPrefsProtected,
                            style: _style(
                              9.5,
                              weight: FontWeight.w400,
                              color: _muted,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: context.l10n.back,
            child: Material(
              color: _surface,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: () => Navigator.pop(context),
                customBorder: const CircleBorder(),
                child: const SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(Icons.arrow_back_rounded, color: _ink, size: 22),
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              context.l10n.navPayment,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(13, weight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 42),
        ],
      ),
    );
  }

  Widget _profileSelector() {
    // UI-4: the 4 px frame is part of each option's target (46 px tall), not
    // padding around the 38 px options.
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _profileOption(
            label: context.l10n.profilePersonal,
            icon: RiderSticker.person,
            selected: !_businessProfile,
            onTap: () => _selectProfile(false),
            frame: const EdgeInsets.fromLTRB(4, 4, 0, 4),
          ),
          _profileOption(
            label: context.l10n.profileBusiness,
            icon: RiderSticker.business,
            selected: _businessProfile,
            onTap: () => _selectProfile(true),
            frame: const EdgeInsets.fromLTRB(0, 4, 4, 4),
          ),
        ],
      ),
    );
  }

  Widget _profileOption({
    required String label,
    required RiderSticker icon,
    required bool selected,
    required VoidCallback onTap,
    required EdgeInsets frame,
  }) {
    return Expanded(
      child: MoveraHitArea(
        label: label,
        selected: selected,
        onTap: onTap,
        child: Padding(
          padding: frame,
          child: Material(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
              onTap: onTap,
              excludeFromSemantics: true,
              borderRadius: BorderRadius.circular(13),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.055),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : const [],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    RiderSmallMark.sticker(icon, box: 16, size: 24),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _style(
                          11.5,
                          weight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected ? _ink : _muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Text(
      label,
      style: _style(
        10,
        weight: FontWeight.w600,
        color: _muted,
      ).copyWith(letterSpacing: 1.25),
    );
  }

  Widget _paymentTile({
    required String id,
    required String title,
    required String detail,
    required String brand,
    VoidCallback? onRemove,
    bool comingSoon = false,
  }) {
    if (comingSoon) {
      return Opacity(
        key: ValueKey('wallet-method-$id-soon'),
        opacity: 0.5,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _brandMark(brand),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _style(12.5, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.paymentComingSoon,
                      style: _style(
                        9.3,
                        weight: FontWeight.w400,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    final selected = _selectedMethod == id;
    return Material(
      key: ValueKey('wallet-method-$id'),
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _selectMethod(id),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 12, onRemove == null ? 14 : 6, 12),
          child: Row(
            children: [
              _brandMark(brand),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _style(12.5, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      selected ? context.l10n.defaultForRides : detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _style(
                        9.3,
                        weight: FontWeight.w400,
                        color: selected ? _accent : _muted,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: selected ? _ink : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? _ink : _line,
                    width: 1.4,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 15,
                      )
                    : null,
              ),
              if (onRemove != null)
                IconButton(
                  key: ValueKey('wallet-remove-$id'),
                  tooltip: context.l10n.removeCard,
                  onPressed: onRemove,
                  // 44 x 44, the tap target floor (compact was 40 x 40).
                  visualDensity: const VisualDensity(
                    horizontal: -1,
                    vertical: -1,
                  ),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: _muted,
                    size: 20,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _brandMark(String brand) {
    Widget logo;
    Color background = Colors.white;

    final savedCard = _cards.byMethodBrand(brand);
    if (savedCard != null) {
      logo = CardBrandLabel(savedCard.brand);
    } else if (brand == 'apple') {
      // Owner rules (G8): no Apple logo; Apple Pay is named as text.
      logo = const Icon(
        Icons.credit_card_rounded,
        color: Color(0xFF11181D),
        size: 22,
      );
    } else if (brand == 'cards') {
      // Branding rule: no Visa/Mastercard logos.
      logo = const Icon(
        Icons.credit_card_rounded,
        color: Color(0xFF11181D),
        size: 22,
      );
    } else if (brand == 'wallet' || brand.startsWith('wallet')) {
      background = const Color(0xFF11181D);
      logo = const Icon(
        Icons.account_balance_wallet_rounded,
        color: Colors.white,
        size: 20,
      );
    } else if (brand == 'cash') {
      background = const Color(0xFFEEF6F0);
      logo = const Icon(
        Icons.payments_outlined,
        color: Color(0xFF1F7A4D),
        size: 20,
      );
    } else {
      logo = const Icon(
        Icons.credit_card_rounded,
        color: Color(0xFF11181D),
        size: 22,
      );
    }

    return Container(
      width: 42,
      height: 38,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: background == Colors.white ? _line : background,
        ),
      ),
      child: brand == 'google'
          ? Transform.scale(scale: 1.18, child: logo)
          : logo,
    );
  }
}

/// Wave 2 (e, pictures e-wallet-1..3, e-wallet-FLOW): the Wallet tab body.
/// "Your wallet", the Movera balance card (credit or card debt rows from
/// builder D, "Used first…", Add voucher code, the gift line), the lock
/// line and the wallet history. The balance is the server's
/// (debtWallet.shownBalance), never computed here.
extension _WalletTab on _WalletHomeState {
  Future<void> _loadTabExtras() async {
    bool first = false;
    bool vouchers = false;
    String? card;
    List<SavedCard> cards = const [];
    String? walletMethod;
    try {
      walletMethod = await (widget.walletMethod ?? _appWalletMethod)();
    } catch (error) {
      // Not readable: no phone wallet on Pay now.
      AppLog.warning(
        'wallet_tab.wallet_method_read_failed',
        extra: {'error': '$error'},
      );
    }
    try {
      card = await (widget.defaultCardId ?? _appDefaultCardId)();
    } catch (error) {
      // Not readable: Pay now without a default card.
      AppLog.warning(
        'wallet_tab.default_card_read_failed',
        extra: {'error': '$error'},
      );
    }
    if (card == null) {
      // The default is not a card (Pay in car, say): the saved cards are
      // still there to pay an unpaid ride with.
      try {
        cards = await (widget.savedCards ?? _appSavedCards)();
      } catch (error) {
        AppLog.warning(
          'wallet_tab.saved_cards_read_failed',
          extra: {'error': '$error'},
        );
      }
    }
    try {
      first = await _wallet.loadUseWalletFirst();
    } catch (error) {
      // Not readable: the switch shows OFF.
      AppLog.warning(
        'wallet_tab.use_wallet_first_read_failed',
        extra: {'error': '$error'},
      );
    }
    try {
      vouchers = await (widget.vouchersAvailable ?? appVouchersEnabled)();
    } catch (error) {
      // Not readable: no voucher row.
      AppLog.warning(
        'wallet_tab.vouchers_read_failed',
        extra: {'error': '$error'},
      );
    }
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() {
      _walletFirst = first;
      _vouchers = vouchers;
      _defaultCardId = card;
      _savedCards = cards;
      _walletMethod = walletMethod;
    });
  }

  Future<void> _setWalletFirst(bool value) async {
    // ignore: invalid_use_of_protected_member
    setState(() => _walletFirst = value);
    // CODE-16: not saved = the switch goes back.
    if (!await _wallet.saveUseWalletFirst(value) && mounted) {
      // ignore: invalid_use_of_protected_member
      setState(() => _walletFirst = !value);
    }
  }

  CardDebtPayer? get _payer {
    if (widget.debtPayer case final payer?) return payer;
    try {
      return CardDebtPayer.forApi(AppScope.instance.api);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _appWalletMethod() async {
    final zone = await currentRiderZone();
    return cardDebtWalletMethod(
      zoneId: zone.id,
      zoneMethods: (await AppScope.instance.riderConfig.forZone(
        zone.id,
      )).paymentMethods,
      api: AppScope.instance.api,
    );
  }

  static Future<List<SavedCard>> _appSavedCards() async {
    final saved = AppScope.instance.savedCards;
    if (!saved.isLoaded) await saved.load();
    return saved.usable();
  }

  /// The rider's default card (personal profile), not just any card.
  static Future<String?> _appDefaultCardId() async {
    final d = await AppScope.instance.profilePaymentDefaults.defaultFor(
      RideProfileKind.personal,
    );
    final id = d.paymentMethodId;
    return d.method == 'card' && id != null && id.isNotEmpty ? id : null;
  }

  Widget _debtRow(CardDebt debt, CardDebtPayer payer) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: CardDebtBalanceRow(
      key: ValueKey('wallet-tab-debt-${debt.tripId}'),
      debt: debt,
      payer: payer,
      // Phone wallet only when the zone lists it, the phone has it set up
      // and the zone's publishable key is there (never on the web).
      walletMethod: _walletMethod,
      savedCardId: _defaultCardId,
      savedCards: _savedCards,
      onPaid: _restore,
      onChangePaymentMethod: _changePaymentMethod,
    ),
  );

  /// d-6 "Change payment method": the Payment methods screen; on return
  /// the tab reads the default card and the wallet again.
  Future<void> _changePaymentMethod() async {
    final open = widget.onChangePaymentMethod ?? _openAppPaymentMethods;
    await open(context);
    if (!mounted) return;
    await _loadTabExtras();
    await _restore();
  }

  Future<void> _openAppPaymentMethods(BuildContext context) =>
      PaymentScreenPage.open(
        context,
        controller: appPaymentScreenController(shownBalance: () async => null),
        onAddPaymentMethod: () => openAppAddPaymentMethod(context),
      );

  static Widget _tabSides(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );

  Widget _walletTab(BuildContext context) {
    final l10n = context.l10n;
    final Widget body;
    if (_failed) {
      body = MoveraEmptyState(
        drawing: RiderPlainDrawing.warning.asset,
        title: l10n.walletLoadFailed,
        message: l10n.walletLoadFailedBody,
        actionLabel: l10n.retry,
        onAction: _restore,
        compact: true,
      );
    } else if (_loading) {
      body = MoveraEmptyState(
        drawing: RiderSticker.clock.asset,
        title: l10n.loadingWallet,
        message: l10n.checkingBalance,
        compact: true,
      );
    } else {
      final payer = (_cardDebt?.debts.isNotEmpty ?? false) ? _payer : null;
      final open = <Widget>[];
      final paid = <Widget>[];
      for (final debt in _cardDebt?.debts ?? const <CardDebt>[]) {
        if (payer == null || debt.status == CardDebtStatus.waived) continue;
        (debt.status == CardDebtStatus.paid ? paid : open).add(
          _debtRow(debt, payer),
        );
      }
      body = MoveraBalanceSection(
        walletTab: true,
        showHeading: false,
        balance: _shown ?? walletBalanceMoney(_balance, _currency),
        walletFirst: _walletFirst,
        onWalletFirstChanged: _setWalletFirst,
        paidWith: null,
        onAddVoucher: _vouchers
            ? () async {
                if (await openAppVoucherSheet(context) == true) _restore();
              }
            : null,
        openDebtRows: open,
        paidDebtRows: paid,
      );
    }
    final history = _wallet.available;
    return WalletActivityScroll(
      pageKey: const ValueKey('wallet-tab-e'),
      top: Padding(
        padding: EdgeInsets.fromLTRB(0, 18, 0, history ? 0 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _tabSides(
              WalletTabHeader(
                title: l10n.walletTabTitle,
                subtitle: l10n.walletTabSubtitle,
              ),
            ),
            const SizedBox(height: 22),
            _tabSides(WalletTabSectionLabel(l10n.moveraBalance)),
            const SizedBox(height: 7),
            body,
            if (history) ...[
              const SizedBox(height: 26),
              _tabSides(WalletHistorySection.heading(l10n)),
            ],
          ],
        ),
      ),
      rows: history
          ? WalletHistorySection(
              key: ValueKey('wallet-history-$_balance'),
              source: widget.history ?? AppScope.instance.walletHistory,
              ownScroll: true,
            )
          : const SizedBox.shrink(),
    );
  }
}
