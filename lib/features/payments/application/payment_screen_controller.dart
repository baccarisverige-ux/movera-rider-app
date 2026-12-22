import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';

/// One row of the Payment methods list (pictures 1a/1l/3a/Ac).
enum PaymentRowKind { applePay, googlePay, cash, card }

@immutable
class PaymentRow {
  const PaymentRow({
    required this.kind,
    required this.value,
    this.card,
    this.comingSoon = false,
    this.expired = false,
  });

  final PaymentRowKind kind;

  /// What a tap selects (and saves as the profile's default).
  final PaymentDefault value;
  final SavedCard? card;

  /// On in admin, not taken yet (v0.18.10, owner G8 item 2): greyed, never
  /// selectable.
  final bool comingSoon;

  /// A saved card past its expiry month: red "Expired · Update card",
  /// never selectable.
  final bool expired;

  bool get selectable => !comingSoon && !expired;
}

/// The ride's own payment choice (Choose a ride), read-only: the brands it
/// can select now (its trip zone, flags, usable cards), the greyed "coming
/// soon" ones and its current brand. The "Payment" sheet opened from the
/// ride lists exactly these (Fable D-2 faults 1 + 2).
@immutable
class RideMethods {
  const RideMethods({
    required this.selectable,
    this.comingSoon = const [],
    this.current,
    this.cardAddable = false,
    this.cardsRead = false,
  });

  final List<String> selectable;
  final List<String> comingSoon;
  final String? current;

  /// D-3: a card can be added for this ride (its trip zone takes card now,
  /// and not on the web).
  final bool cardAddable;

  /// The saved cards were read for this very list: the first rows are built
  /// from that read, not from a second one.
  final bool cardsRead;

  /// The same methods with [brand] as the ride's method now.
  RideMethods withCurrent(String brand) => RideMethods(
    selectable: selectable.contains(brand)
        ? selectable
        : [brand, ...selectable],
    comingSoon: comingSoon,
    current: brand,
    cardAddable: cardAddable,
    cardsRead: cardsRead,
  );
}

/// Payment screens D-2 (pictures 1a/1b/1i/2i/1l/2l, 3a/3b/3c/4a/Ac/Ad): the
/// state of the ONE Payment methods body shown by the "Payment" sheet (from
/// the category pay row) and the Payments tab of Wallet & Payments.
/// - Rows: Apple Pay on iOS / Google Pay on Android (never both), Pay in car,
///   the saved cards (only while the zone offers card; card off: no rows, no
///   error).
/// - The selected row is the profile's default
///   ([ProfilePaymentDefaultController]); a tap selects it and saves it as
///   that profile's default; "Saved as your default for `profile` rides" is
///   shown only after a save that succeeded, until the profile is switched
///   or the screen closes; a failed save puts the selection back.
/// - Personal / Business is the ONE shared choice ([loadBusiness] /
///   [saveBusiness], `RideProfileChoice`), hidden with the switch where the
///   Business profile is off (FLOW-11).
/// - The balance is read through ONE getter ([shownBalance]); this class
///   does no money math.
class PaymentScreenController extends ChangeNotifier {
  PaymentScreenController({
    required ProfilePaymentDefaultController defaults,
    required SavedCardsController cards,
    required Future<MethodOffer> Function(String method) offer,
    required Future<Money?> Function() shownBalance,
    required Future<bool> Function() loadBusiness,
    required Future<void> Function(bool business) saveBusiness,
    this.businessAllowed = true,
    this.initialMethods,
    this.listZoneId,
    this.ride,
    this.cardAddable,
    this.vouchersAvailable,
    TargetPlatform Function()? platform,
    DateTime Function()? clock,
  }) : _defaults = defaults,
       _cards = cards,
       _offer = offer,
       _shownBalance = shownBalance,
       _loadBusiness = loadBusiness,
       _saveBusiness = saveBusiness,
       _platform = platform ?? (() => defaultTargetPlatform),
       _clock = clock ?? DateTime.now;

  final ProfilePaymentDefaultController _defaults;
  final SavedCardsController _cards;
  final Future<MethodOffer> Function(String method) _offer;
  final Future<Money?> Function() _shownBalance;
  final Future<bool> Function() _loadBusiness;
  final Future<void> Function(bool business) _saveBusiness;
  final TargetPlatform Function() _platform;
  final DateTime Function() _clock;

  /// `flags.businessProfile`: off → Personal only, no switch, no Receipts.
  final bool businessAllowed;

  /// Set by the sheet opened from a ride: rows = what the ride can select,
  /// the ride's method shown selected, a plain close answers nothing.
  final RideMethods Function()? ride;

  /// Plan job 6: the zone [rows] was built with, sent with a saved default
  /// so the server checks the same zone. Null = not known.
  final String? Function()? listZoneId;

  /// D-3: whether "+ Add payment method" is shown (the zone takes card now,
  /// not the web). Null = never; the ride sheet asks [ride] instead.
  final Future<bool> Function()? cardAddable;

  /// D-V: whether "Add voucher code" is shown (RiderAppConfig.vouchersEnabled
  /// of the screen's zone). Null = never.
  final Future<bool> Function()? vouchersAvailable;

  /// Rule D: the methods listed at once, before the zone's config answers
  /// (a live build: Pay in car only); null = nothing until it answers.
  final List<String>? initialMethods;

  bool _business = false;
  List<PaymentRow> _rows = const [];
  PaymentDefault? _selected;
  RideProfileKind? _savedFor;
  Money? _balance;
  bool _loaded = false;
  bool _saveFailed = false;
  int _edits = 0;

  /// A tap or a profile switch happened on this screen.
  bool _changed = false;
  bool _switched = false;
  bool _canAddCard = false;

  /// D-3: "+ Add payment method" is shown (card is on in this zone now).
  bool get canAddCard => _canAddCard;

  bool _canAddVoucher = false;

  /// D-V: "Add voucher code" is shown (vouchers on in this zone now).
  bool get canAddVoucher => _canAddVoucher;

  bool get business => businessAllowed && _business;
  RideProfileKind get profile =>
      business ? RideProfileKind.business : RideProfileKind.personal;
  List<PaymentRow> get rows => _rows;
  PaymentDefault? get selected => _selected;
  bool get loaded => _loaded;

  /// The profile the last successful tap saved for; null otherwise.
  RideProfileKind? get savedFor => _savedFor;

  /// What the ride sheet answers when it closes: the selected brand after a
  /// tap or a profile switch, else null (the ride stays as it was); null too
  /// when it is the ride's method already.
  String? get rideAnswer {
    final brand = _selected?.brand;
    if (!_changed || brand == ride?.call().current) return null;
    return brand;
  }

  /// The last tap's save failed (the selection went back).
  bool get saveFailed => _saveFailed;
  Money? get balance => _balance;

  bool isSelected(PaymentRow row) => row.value == _selected;

  /// The selected method's row (for "the rest is paid with `method`").
  PaymentRow? get selectedRow {
    for (final row in _rows) {
      if (isSelected(row)) return row;
    }
    return null;
  }

  Future<void> load() async {
    final edits = _edits;
    final business = businessAllowed && await _loadBusiness();
    if (edits == _edits) _business = business;
    await _reload();
  }

  Future<void> _reload() async {
    final edits = _edits;
    final initial = initialMethods;
    if (!_loaded && initial != null) {
      _rows = _provisionalRows(initial);
      notifyListeners();
      if (initial.contains('card')) {
        await _loadCards();
        if (edits != _edits || _loaded) return;
        _rows = [..._provisionalRows(initial), ..._cardRows()];
        notifyListeners();
      }
    }
    // Each part shows as soon as it is known (a slow wallet or default read
    // never hides the methods).
    final rows = await _buildRows();
    if (edits != _edits) return;
    _rows = rows;
    _loaded = true;
    _canAddCard = await _cardAddable();
    if (edits != _edits) return;
    _canAddVoucher = await _vouchersAvailable();
    if (edits != _edits) return;
    // Until the default answers, Pay in car is marked (as the Payments tab
    // always did); a tap meanwhile wins over the late answer.
    _selected ??= rows.any((r) => r.kind == PaymentRowKind.cash)
        ? const PaymentDefault(method: 'cash')
        : null;
    notifyListeners();
    final balance = await _readBalance();
    if (edits != _edits) return;
    _balance = balance;
    notifyListeners();
    // The ride sheet shows the ride's own method until a profile switch;
    // elsewhere (and when the ride has none) the profile's default.
    final current = ride?.call().current;
    var selected = ride != null && !_switched && current != null
        ? PaymentDefault.fromBrand(current)
        : await _defaults.defaultFor(profile);
    if (edits != _edits) return;
    // After Switch on the ride sheet: the other profile's default only when
    // the ride can use it; else the ride's own method stays (Fable D-3
    // carry-over).
    if (ride != null &&
        current != null &&
        !rows.any((r) => r.selectable && r.value.brand == selected.brand)) {
      selected = PaymentDefault.fromBrand(current);
    }
    _selected = selected;
    notifyListeners();
  }

  Future<bool> _vouchersAvailable() async {
    try {
      return await vouchersAvailable?.call() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _cardAddable() async {
    final ride = this.ride;
    if (ride != null) return ride().cardAddable;
    try {
      return await cardAddable?.call() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<Money?> _readBalance() async {
    try {
      return await _shownBalance();
    } catch (error) {
      AppLog.warning(
        'payments.screen_balance_failed',
        extra: {'error': '$error'},
      );
      return null;
    }
  }

  List<PaymentRow> _provisionalRows(List<String> methods) {
    final ios = _platform() == TargetPlatform.iOS;
    final android = _platform() == TargetPlatform.android;
    return [
      if (ios && methods.contains('apple_pay'))
        const PaymentRow(
          kind: PaymentRowKind.applePay,
          value: PaymentDefault(method: 'apple_pay'),
        ),
      if (android && methods.contains('google_pay'))
        const PaymentRow(
          kind: PaymentRowKind.googlePay,
          value: PaymentDefault(method: 'google_pay'),
        ),
      if (methods.contains('cash'))
        const PaymentRow(
          kind: PaymentRowKind.cash,
          value: PaymentDefault(method: 'cash'),
        ),
    ];
  }

  /// Whether the ride's rows were built before (later builds read again).
  bool _rideRowsBuilt = false;

  /// The cards just read for [methods] are enough for its rows. A card of
  /// the ride that is not among them (a failed read, a card added on another
  /// phone) is asked for once more, as before.
  bool _cardsJustRead(RideMethods methods) =>
      methods.cardsRead &&
      !_rideRowsBuilt &&
      methods.selectable.every(
        (brand) =>
            !brand.startsWith('card:') || _cards.byMethodBrand(brand) != null,
      );

  Future<List<PaymentRow>> _rideRows(RideMethods methods) async {
    if (!_cardsJustRead(methods)) await _loadCards();
    _rideRowsBuilt = true;
    PaymentRow? rowOf(String brand, {required bool comingSoon}) {
      final value = PaymentDefault.fromBrand(brand);
      switch (value.method) {
        case 'apple_pay':
          return PaymentRow(
            kind: PaymentRowKind.applePay,
            value: value,
            comingSoon: comingSoon,
          );
        case 'google_pay':
          return PaymentRow(
            kind: PaymentRowKind.googlePay,
            value: value,
            comingSoon: comingSoon,
          );
        case 'cash':
          return PaymentRow(
            kind: PaymentRowKind.cash,
            value: value,
            comingSoon: comingSoon,
          );
        case 'cards':
          return const PaymentRow(
            kind: PaymentRowKind.card,
            value: PaymentDefault(method: 'card'),
            comingSoon: true,
          );
        case 'card':
          final card = _cards.byId(value.paymentMethodId ?? '');
          if (card == null) return null;
          return PaymentRow(
            kind: PaymentRowKind.card,
            value: value,
            card: card,
            comingSoon: comingSoon,
            expired: card.expiredAt(_clock()),
          );
      }
      // The wallet is the Movera balance section; anything else is not a row.
      return null;
    }

    final rows = <PaymentRow>[
      for (final brand in methods.selectable) ?rowOf(brand, comingSoon: false),
      for (final brand in methods.comingSoon) ?rowOf(brand, comingSoon: true),
    ];
    // The pictures' order: Apple / Google Pay, Pay in car, cards.
    const order = [
      PaymentRowKind.applePay,
      PaymentRowKind.googlePay,
      PaymentRowKind.cash,
      PaymentRowKind.card,
    ];
    rows.sort((a, b) {
      final k = order.indexOf(a.kind).compareTo(order.indexOf(b.kind));
      if (k != 0) return k;
      return (a.comingSoon ? 1 : 0).compareTo(b.comingSoon ? 1 : 0);
    });
    return rows;
  }

  Future<List<PaymentRow>> _buildRows() async {
    final ride = this.ride;
    if (ride != null) return _rideRows(ride());
    final rows = <PaymentRow>[];
    final ios = _platform() == TargetPlatform.iOS;
    final android = _platform() == TargetPlatform.android;
    Future<void> add(PaymentRowKind kind, String method) async {
      var offer = await _offer(method);
      // Rule D: Pay in car is always there until a loaded config says off.
      if (method == 'cash' && offer == MethodOffer.unknown) {
        offer = MethodOffer.available;
      }
      if (offer == MethodOffer.available || offer == MethodOffer.comingSoon) {
        rows.add(
          PaymentRow(
            kind: kind,
            value: PaymentDefault(method: method),
            comingSoon: offer == MethodOffer.comingSoon,
          ),
        );
      }
    }

    if (ios) await add(PaymentRowKind.applePay, 'apple_pay');
    if (android) await add(PaymentRowKind.googlePay, 'google_pay');
    await add(PaymentRowKind.cash, 'cash');
    final card = await _offer('card');
    if (card == MethodOffer.available) {
      await _loadCards();
      rows.addAll(_cardRows());
    } else if (card == MethodOffer.comingSoon) {
      // On in admin, not taken yet: one greyed "Card" row (as before).
      rows.add(
        const PaymentRow(
          kind: PaymentRowKind.card,
          value: PaymentDefault(method: 'card'),
          comingSoon: true,
        ),
      );
    }
    return rows;
  }

  Future<void> _loadCards() async {
    try {
      await _cards.load();
    } catch (error) {
      AppLog.warning(
        'payments.screen_cards_failed',
        extra: {'error': '$error'},
      );
    }
  }

  List<PaymentRow> _cardRows() {
    final now = _clock();
    return [
      for (final card in _cards.list())
        PaymentRow(
          kind: PaymentRowKind.card,
          value: PaymentDefault(method: 'card', paymentMethodId: card.id),
          card: card,
          expired: card.expiredAt(now),
        ),
    ];
  }

  /// A tap on a row: select it and save it as the profile's default.
  Future<void> select(PaymentRow row) async {
    if (!row.selectable || isSelected(row)) return;
    _edits++;
    _changed = true;
    final before = _selected;
    final savingFor = profile;
    _selected = row.value;
    _savedFor = null;
    _saveFailed = false;
    notifyListeners();
    try {
      await _defaults.setDefault(
        savingFor,
        row.value,
        zoneId: listZoneId?.call(),
      );
      if (savingFor != profile) return;
      _savedFor = savingFor;
    } catch (error) {
      AppLog.warning(
        'payments.screen_save_default_failed',
        extra: {'error': '$error'},
      );
      if (savingFor != profile) return;
      _selected = before;
      _saveFailed = true;
    }
    notifyListeners();
  }

  /// "Switch": the other profile; its own default is read again.
  Future<void> switchProfile() async {
    if (!businessAllowed) return;
    _edits++;
    _changed = true;
    _switched = true;
    _business = !_business;
    _savedFor = null;
    _saveFailed = false;
    notifyListeners();
    try {
      await _saveBusiness(_business);
    } catch (error) {
      AppLog.warning(
        'payments.screen_profile_save_failed',
        extra: {'error': '$error'},
      );
    }
    await _reload();
  }
}
