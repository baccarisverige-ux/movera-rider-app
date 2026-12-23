import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reader_names.dart';

/// The finder of English screen-reader names sees one: a planted English
/// name on a Swedish screen is found, its Swedish words are not.
void main() {
  for (final (code, english, own) in [
    ('sv', 'Location access is off', 'Platsåtkomst är avstängd'),
    ('fr', 'Location access is off', "L'accès à la localisation est désactivé"),
  ]) {
    testWidgets('$code: an English name is found, its own words are not', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              Semantics(
                label: english,
                child: const SizedBox(width: 9, height: 9),
              ),
              Tooltip(message: own, child: const SizedBox(width: 9, height: 9)),
            ],
          ),
        ),
      );
      final found = englishReaderNames(tester, code);
      semantics.dispose();
      expect(found, ['"$english" holds "$english"']);
    });
  }
}
