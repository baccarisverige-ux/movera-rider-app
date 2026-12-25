import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/ride_card_debt.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_selection/presentation/card_debt_quote_line.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';

/// "Search again": what the rider owes and the new ride takes, on the ended
/// ride's sheet above its button (contract debtWallet.nextRide "shown before
/// confirm"). One per ended ride; it remembers what the rider has seen.
class SearchAgainDebt extends ChangeNotifier {
  SearchAgainDebt({
    required this.method,
    required this.bookedBrand,
    required this.currency,
  });

  /// The method now, and the ended ride's while that one is only a label.
  final RidePaymentMethod method;
  final String? bookedBrand;
  final String currency;

  /// Tests: the wallet's answer.
  @visibleForTesting
  static Future<Money?> Function(String currency)? debugRead;

  Money? _card;
  Money? _seenCard;
  bool _asked = false;
  bool _quoted = false;

  Money? get _cardNow =>
      cardDebtForMethod(method.rebookBrand(bookedBrand), _card);

  /// The sheet opened: the unpaid card rides are read once, only for a
  /// method that takes them.
  void _open() {
    const any = Money(1, 'SEK');
    if (_asked ||
        cardDebtForMethod(method.rebookBrand(bookedBrand), any) == null) {
      return;
    }
    _asked = true;
    unawaited(_read());
  }

  Future<void> _read() async {
    final owed = await rideCardDebt(debugRead ?? appRideCardDebt, currency);
    // A quote is newer than this answer.
    if (_quoted || owed == null) return;
    _card = owed;
    notifyListeners();
  }

  /// Whether the rider has seen what [quote] takes. If not, nothing may be
  /// ordered: the sheet is shown again, now with the line.
  bool seen(RideQuote quote) {
    _quoted = true;
    _card = quote.cardDebt;
    return _cardNow == null || _cardNow == _seenCard;
  }
}

/// The lines of [debt] on the sheet; nothing while there is none.
class SearchAgainDebtLines extends StatefulWidget {
  const SearchAgainDebtLines(this.debt, {super.key});

  final SearchAgainDebt debt;

  @override
  State<SearchAgainDebtLines> createState() => _SearchAgainDebtLinesState();
}

class _SearchAgainDebtLinesState extends State<SearchAgainDebtLines> {
  @override
  void initState() {
    super.initState();
    widget.debt._open();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.debt,
    builder: (context, _) {
      final card = widget.debt._seenCard = widget.debt._cardNow;
      if (card == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: CardDebtQuoteLine(rideId: 'search-again', debt: card),
      );
    },
  );
}
