import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/card_debt_quote_line.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P3 step 8 point 5 (owner W4b; contract v0.18.228 debtWallet.nextRide +
/// texts.quoteLine): before confirm, Quote.cardDebt is shown ONLY when the
/// chosen method is card / Apple Pay / Google Pay; nothing for pay in car,
/// the wallet alone, or when the quote has none.
Map<String, dynamic> _quote({Object? cardDebt}) => {
  'quoteId': 'qte_228',
  'categoryId': 'economy',
  'total': {'amountMinor': 12900, 'currency': 'SEK'},
  'fareLines': [
    {
      'code': 'base',
      'amount': {'amountMinor': 12900, 'currency': 'SEK'},
    },
  ],
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(minutes: 5))
      .toIso8601String(),
  'cardDebt': ?cardDebt,
};

// Read once at the top (not inside a test case), like the J10 tests.
String get _tiles => File(
  'lib/features/ride_selection/presentation/select_ride_tiles.dart',
).readAsStringSync();

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  test('only card or a saved card take the card debt', () {
    const debt = Money(18000, 'SEK');
    for (final brand in ['card', 'card:pm_1']) {
      expect(cardDebtForMethod(brand, debt), debt, reason: brand);
    }
    // An Apple Pay / Google Pay ride takes no older debt (contract
    // cardPayments.walletNeverAutomatic).
    for (final brand in ['apple', 'apple_pay', 'google', 'google_pay']) {
      expect(cardDebtForMethod(brand, debt), isNull, reason: brand);
    }
    for (final brand in [null, 'cash', 'wallet', 'swish', '']) {
      expect(cardDebtForMethod(brand, debt), isNull, reason: '$brand');
    }
    expect(cardDebtForMethod('card', null), isNull);
  });

  test('the controller getter follows the chosen method', () {
    final selection = RideSelectionController(currency: 'SEK');
    addTearDown(selection.dispose);
    selection.adoptQuote(
      'economy',
      ApiQuoteRepository.contractQuoteOf(
        _quote(cardDebt: {'amountMinor': 18000, 'currency': 'SEK'}),
      )!,
    );
    final brand = selection.selectedPaymentItem()?.brand;
    expect(
      selection.quoteCardDebtFor('economy'),
      cardDebtForMethod(brand, const Money(18000, 'SEK')),
    );
    selection.selectPaymentByBrand('cash');
    if (selection.selectedPaymentItem()?.brand == 'cash') {
      expect(
        selection.quoteCardDebtFor('economy'),
        isNull,
        reason: 'pay in car never collects a card debt (Q15)',
      );
    }
    selection.adoptQuote(
      'economy',
      ApiQuoteRepository.contractQuoteOf(_quote())!,
    );
    expect(selection.quoteCardDebtFor('economy'), isNull);
  });

  testWidgets('the line reads debtWallet.texts.quoteLine with the amount', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CardDebtQuoteLine(rideId: 'economy', debt: Money(18000, 'SEK')),
        ),
      ),
    );
    expect(
      find.text(
        'Unpaid from an earlier ride: ${formatMoney(const Money(18000, 'SEK'))}. It is charged together with this ride.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('select-ride-card-debt-economy')),
      findsOneWidget,
    );
  });

  test('Choose your ride calls it once, beside the walletDebt line', () {
    final tiles = _tiles;
    expect(RegExp('CardDebtQuoteLine\\(').allMatches(tiles).length, 1);
    final debtCall = tiles.indexOf('_quoteDebtLine(ride, debt)');
    final cardCall = tiles.indexOf('CardDebtQuoteLine(');
    expect(cardCall > debtCall && cardCall - debtCall < 200, isTrue);
  });
}
