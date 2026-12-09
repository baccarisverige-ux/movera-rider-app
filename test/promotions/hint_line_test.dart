// PROMOTIONS a4 (P3, plan/PROMOTIONS-STEPS-S2.md): a voucher that saves less
// than an enrolled promotion shows ONE line "Remove the code to use a better
// offer". New widget, not mounted on Choose a ride yet (b6); setting OFF hides it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/presentation/better_offer_hint_line.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

Map<String, dynamic> _quote({Object? hint}) => {
  'quoteId': 'q1',
  'categoryId': 'economy',
  'total': {'amountMinor': 9000, 'currency': 'SEK'},
  'fareLines': <Object>[],
  'expiresAt': '2030-01-01T00:00:00Z',
  'betterOfferHint': ?hint,
};

void main() {
  test('the quote reads betterOfferHint', () {
    expect(
      ApiQuoteRepository.contractQuoteOf(_quote(hint: true))!.betterOfferHint,
      isTrue,
    );
    expect(
      ApiQuoteRepository.contractQuoteOf(_quote(hint: false))!.betterOfferHint,
      isFalse,
    );
    expect(
      ApiQuoteRepository.contractQuoteOf(
        _quote(hint: {'savingMinor': 300}),
      )!.betterOfferHint,
      isTrue,
    );
  });

  const texts = {
    'en': 'Remove the code to use a better offer',
    'sv': 'Ta bort koden för att få ett bättre erbjudande',
    'fr': "Retirez le code pour profiter d'une meilleure offre",
  };
  for (final MapEntry(key: lang, value: text) in texts.entries) {
    test('the hint text in $lang', () {
      expect(lookupAppLocalizations(Locale(lang)).promoBetterOfferHint, text);
    });
  }

  testWidgets('one hint line', (tester) async {
    await tester.pumpWidget(
      _app(const BetterOfferHintLine(enabled: true, show: true)),
    );
    expect(find.text(texts['en']!), findsOneWidget);
  });

  testWidgets('no hint from the server: no line', (tester) async {
    await tester.pumpWidget(
      _app(const BetterOfferHintLine(enabled: true, show: false)),
    );
    expect(find.text(texts['en']!), findsNothing);
  });

  testWidgets('setting OFF: no line even with a hint', (tester) async {
    await tester.pumpWidget(
      _app(const BetterOfferHintLine(enabled: false, show: true)),
    );
    expect(find.text(texts['en']!), findsNothing);
  });
}
