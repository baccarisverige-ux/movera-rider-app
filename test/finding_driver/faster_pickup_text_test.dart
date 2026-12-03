import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Owner 2026-12-03 (job-faster-pickup-text): the small closed raise row on
/// the search sheet reads "Lägg till pengar för snabbare upphämtning" /
/// "Add money for faster pickup" / fr. Behaviour unchanged. Failed first.
Widget _app(String lang) => MaterialApp(
  locale: Locale(lang),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: RaiseBidRow(
        priceText: '259 kr',
        steps: const [20, 40, 60],
        stepLabel: (s) => '+$s kr',
        onRaise: (_) {},
      ),
    ),
  ),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  const texts = {
    'sv': 'Lägg till pengar för snabbare upphämtning',
    'en': 'Add money for faster pickup',
    'fr': "Ajouter de l'argent pour une prise en charge plus rapide",
  };
  for (final e in texts.entries) {
    testWidgets('raise row reads the owner text (${e.key}), closed', (
      tester,
    ) async {
      L10n.use(e.key);
      await tester.pumpWidget(_app(e.key));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(e.value, findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Höj ditt bud', findRichText: true),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('raise-bid-step-40')), findsNothing);
    });
  }
}
