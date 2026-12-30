import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

import '../contracts/contract_fixtures.dart';

/// Orbit repair 2026-12-29 (Rules plan/reports/ORBIT-FABLE-CHECK-2026-12-29.md
/// A1 and A4; owner 2026-12-29, choice a): the AI in the support chat is called
/// Orbit, one word, the same in Swedish, French and English, as the contract
/// says. The French line under the name has the typographic apostrophe, as the
/// driver app has it.
void main() {
  for (final lang in ['sv', 'fr', 'en']) {
    test('the AI is called Orbit in $lang', () {
      expect(lookupAppLocalizations(Locale(lang)).supportAiName, 'Orbit');
    });
  }
  test('French: "Agent d’assistance IA" with the right apostrophe', () {
    final fr = lookupAppLocalizations(const Locale('fr')).supportAiAgent;
    expect(fr, 'Agent d’assistance IA');
    expect(fr.contains("'"), isFalse);
  });
  test('the app word is the contract copy\'s name', () {
    // The contract copy read as data (test/contracts/contract_fixtures.dart).
    final words =
        ((contract['supportDesk'] as Map)['aiFirst'] as Map)['words'] as Map;
    expect(words['name'], 'Orbit');
    for (final lang in ['sv', 'fr', 'en']) {
      expect(
        lookupAppLocalizations(Locale(lang)).supportAiName,
        words['name'],
        reason: lang,
      );
    }
  });
}
