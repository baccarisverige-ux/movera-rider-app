import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Plan job 2 (B11, owner 2026-12-22): the payment method the search screen
/// names, "Apple Pay", "Visa •••• 1234" or Pay in the car. It follows
/// [RidePaymentMethod] (the server's answer, a switch during the search)
/// and tells its listeners when the name changes.
///
/// After a switch to a saved card the method knows only `card:<pm>`; its
/// brand and last four digits come from the rider's saved cards.
class SearchPaymentName extends ChangeNotifier {
  SearchPaymentName(this._method, {SavedCardsController Function()? cards})
    : _cards = cards ?? _appCards {
    _method.addListener(_changed);
    unawaited(_findCard());
  }

  static SavedCardsController _appCards() => AppScope.instance.savedCards;

  final RidePaymentMethod _method;
  final SavedCardsController Function() _cards;
  bool _disposed = false;

  void _changed() {
    notifyListeners();
    unawaited(_findCard());
  }

  bool get _cardWithoutName =>
      _method.value.startsWith('card:') &&
      paymentLabelFor(_method.label) == L10n.current.payCard;

  /// Reads the saved cards once when only the card's id is known. A failed
  /// read keeps the plain "Card".
  Future<void> _findCard() async {
    if (!_cardWithoutName) return;
    final cards = _cards();
    if (cards.byMethodBrand(_method.value) != null) return;
    try {
      await cards.load();
    } catch (_) {
      return;
    }
    if (!_disposed) notifyListeners();
  }

  /// The method's name; null = Pay in the car.
  String? get name {
    final value = _method.value;
    if (value == 'cash' || L10n.isCashLabel(value)) return null;
    if (_cardWithoutName) {
      final card = _cards().byMethodBrand(value);
      if (card != null) return card.displayName;
    }
    return paymentLabelFor(_method.label);
  }

  /// The address card's line: "Apple Pay · 3,00 kr", or the owner's own
  /// words for Pay in the car.
  String line(AppLocalizations l10n, String price) {
    final method = name;
    return method == null ? l10n.searchPayInCarLine(price) : '$method · $price';
  }

  @override
  void dispose() {
    _disposed = true;
    _method.removeListener(_changed);
    super.dispose();
  }
}
