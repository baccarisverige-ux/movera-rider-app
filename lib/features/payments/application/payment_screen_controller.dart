import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/application/payment_screen_memory.dart';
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
    this.memory,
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

  /// Job C9: what this rider's screen showed earlier in this app run; shown
  /// at once, then corrected in place. Null = none (the ride sheet).
  final PaymentScreenMemory? memory;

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

  /// Job C9: which parts have answered (or were known from [memory]).
  bool _balanceKnown = false;
  bool _balanceAnswered = false;
  bool _vouchersKnown = false;
  bool _cardAddKnown = false;
  bool _defaultKnown = false;
  bool _restored = false;

  /// One number per reload; an older reload's late answers are dropped.
  int _loads = 0;

  /// The balance is known (a failed read leaves the last known one, or
  /// none: then its place stays a quiet block).
  bool get balanceKnown => _balanceKnown;

  /// The selected mark is the rider's own default (or the last known one).
  bool get defaultKnown => _defaultKnown;

  /// Every part that sets the screen's layout has answered: the methods,
  /// the balance (or its read failed), "Add voucher code" and "+ Add
  /// payment method". The mark is filled in place later.
  bool get layoutKnown =>
      _loaded && _balanceAnswered && _vouchersKnown && _cardAddKnown;

  /// The screen came from [memory] (a second opening).
  bool get restored => _restored;

  /// C9: an unknown balance or method list is a quiet block, never "0,00"
  /// (the Payments tab, the screen with a [memory]); elsewhere as before.
  bool get balanceUnknownQuiet => memory != null;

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

  /// Job C9: every read starts at once (the zone's methods, the saved
  /// cards, "+ Add payment method", vouchers, the balance, the default);
  /// each part shows as soon as it answers; what [memory] knew shows first.
  /// One failed read never hides the others.
  Future<void> load() async {
    _restore();
    final edits = _edits;
    final signIn = memory?.signIn;
    final business = _readBusiness().then((business) {
      if (edits == _edits && _sameSignIn(signIn)) _business = business;
    });
    await _reload(before: business);
  }

  Future<bool> _readBusiness() async {
    if (!businessAllowed) return false;
    try {
      return await _loadBusiness();
    } catch (error) {
      AppLog.warning(
        'payments.screen_profile_read_failed',
        extra: {'error': '$error'},
      );
      return _business;
    }
  }

  void _restore() {
    final known = memory?.screen;
    if (known == null || _restored || _loaded) return;
    _restored = true;
    _business = known.business;
    _rows = known.rows;
    _loaded = true;
    _selected = known.selected;
    _balance = known.balance;
    _balanceKnown = known.balanceKnown;
    _balanceAnswered = true;
    _canAddCard = known.canAddCard;
    _cardAddKnown = true;
    _canAddVoucher = known.canAddVoucher;
    _vouchersKnown = true;
    notifyListeners();
  }

  /// Still the sign-in [signIn] was noted under (always, without memory).
  bool _sameSignIn(int? signIn) => memory?.signIn == signIn;

  void _remember() {
    final memory = this.memory;
    if (memory == null || !_loaded) return;
    memory.screen = PaymentScreenSnapshot(
      business: _business,
      rows: _rows,
      selected: _selected,
      balance: _balance,
      balanceKnown: _balanceKnown,
      canAddCard: _canAddCard,
      canAddVoucher: _canAddVoucher,
    );
  }

  /// [before]: what must be known before the default is read (the
  /// profile); the other reads do not wait for it.
  Future<void> _reload({Future<void>? before}) async {
    final load = ++_loads;
    final edits = _edits;
    // C9 privacy: an answer of an older sign-in is dropped, here and in
    // the memory (L's NO).
    final signIn = memory?.signIn;
    bool current() => load == _loads && _sameSignIn(signIn);
    void show() {
      _remember();
      notifyListeners();
    }

    // The saved cards are read together with the zone's methods; they are
    // listed only where the zone takes card (as before).
    final cards = ride == null ? _loadCards() : null;
    final initial = initialMethods;
    if (!_loaded && initial != null) {
      _rows = _provisionalRows(initial);
      notifyListeners();
      if (initial.contains('card')) {
        unawaited(
          cards?.then((_) {
            if (!current() || _loaded) return;
            _rows = [..._provisionalRows(initial), ..._cardRows()];
            notifyListeners();
          }),
        );
      }
    }
    final rows = _buildRows(cards).then((rows) {
      if (!current()) return rows;
      _rows = rows;
      _loaded = true;
      show();
      return rows;
    });
    final cardAdd = _cardAddable().then((value) {
      if (!current()) return;
      _canAddCard = value;
      _cardAddKnown = true;
      show();
    });
    final vouchers = _vouchersAvailable().then((value) {
      if (!current()) return;
      _canAddVoucher = value;
      _vouchersKnown = true;
      show();
    });
    final balance = _readBalance().then((value) {
      if (!current()) return;
      _balanceAnswered = true;
      if (value case (final Money? money,)) {
        _balance = money;
        _balanceKnown = true;
      }
      show();
    });
    final selected = () async {
      await before;
      // The ride sheet shows the ride's own method until a profile switch;
      // elsewhere (and when the ride has none) the profile's default.
      final ride = this.ride;
      final rideCurrent = ride?.call().current;
      PaymentDefault selected;
      if (ride != null && !_switched && rideCurrent != null) {
        selected = PaymentDefault.fromBrand(rideCurrent);
      } else {
        try {
          selected = await _defaults.defaultFor(profile);
        } catch (error) {
          // Until it is known: no mark, or the last known one (C9).
          AppLog.warning(
            'payments.screen_default_failed',
            extra: {'error': '$error'},
          );
          return;
        }
      }
      if (ride != null && rideCurrent != null) {
        // After Switch on the ride sheet: the other profile's default only
        // when the ride can use it; else the ride's own method stays (Fable
        // D-3 carry-over).
        final listed = await rows;
        if (!listed.any(
          (r) => r.selectable && r.value.brand == selected.brand,
        )) {
          selected = PaymentDefault.fromBrand(rideCurrent);
        }
      }
      // A tap meanwhile wins over the late answer.
      if (!current() || edits != _edits) return;
      _selected = selected;
      _defaultKnown = true;
      show();
    }();
    await Future.wait([rows, cardAdd, vouchers, balance, selected]);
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

  /// The balance's answer; null when the read failed (C9: then the last
  /// known one stays).
  Future<(Money?,)?> _readBalance() async {
    try {
      return (await _shownBalance(),);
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

  /// [cards]: the saved cards' read, started with the others (C9).
  Future<List<PaymentRow>> _buildRows(Future<void>? cards) async {
    final ride = this.ride;
    if (ride != null) return _rideRows(ride());
    final ios = _platform() == TargetPlatform.iOS;
    final android = _platform() == TargetPlatform.android;
    Future<PaymentRow?> rowOf(PaymentRowKind kind, String method) async {
      var offer = await _offerOf(method);
      // Rule D: Pay in car is always there until a loaded config says off.
      if (method == 'cash' && offer == MethodOffer.unknown) {
        offer = MethodOffer.available;
      }
      if (offer == MethodOffer.available || offer == MethodOffer.comingSoon) {
        return PaymentRow(
          kind: kind,
          value: PaymentDefault(method: method),
          comingSoon: offer == MethodOffer.comingSoon,
        );
      }
      return null;
    }

    final listed = await Future.wait([
      if (ios) rowOf(PaymentRowKind.applePay, 'apple_pay'),
      if (android) rowOf(PaymentRowKind.googlePay, 'google_pay'),
      rowOf(PaymentRowKind.cash, 'cash'),
    ]);
    final card = await _offerOf('card');
    final rows = <PaymentRow>[...listed.nonNulls];
    if (card == MethodOffer.available) {
      await (cards ?? _loadCards());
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

  /// C9: a method whose offer cannot be read is not listed (Pay in car:
  /// Rule D above); the other rows still show.
  Future<MethodOffer> _offerOf(String method) async {
    try {
      return await _offer(method);
    } catch (error) {
      AppLog.warning(
        'payments.screen_offer_failed',
        extra: {'method': method, 'error': '$error'},
      );
      return MethodOffer.unknown;
    }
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
