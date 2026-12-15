import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fable plan step 16 (owner order): the demo Add card form is deleted. No
/// field in the app may take a card number or CVC outside Stripe's own
/// sheet, so lib/features/payments holds no text field at all and no
/// raw-card method (number checks, Luhn, brand from digits, CVC, a save that
/// takes a card number). Comments are ignored.
void main() {
  final files = Directory('lib/features/payments')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  String code(File file) => file
      .readAsLinesSync()
      .map((line) {
        final i = line.indexOf('//');
        return i < 0 ? line : line.substring(0, i);
      })
      .join('\n');

  final forbidden = <String, RegExp>{
    'a text field': RegExp(
      r'\b(TextField|TextFormField|EditableText|CupertinoTextField)\b',
    ),
    'a card number': RegExp(r'cardNumber|\bnumber\s*:|String\s+number\b'),
    'a CVC': RegExp(r'cvc', caseSensitive: false),
    'a Luhn check': RegExp(r'luhn', caseSensitive: false),
    'a brand from digits': RegExp(r'detectBrand|brandRejected|groupDigits'),
    'a number check': RegExp(r'numberValid|digitsOnly'),
  };

  test('lib/features/payments exists and has Dart files', () {
    expect(files, isNotEmpty);
  });

  for (final MapEntry(key: what, value: pattern) in forbidden.entries) {
    test('no $what under lib/features/payments', () {
      final hits = <String>[
        for (final file in files)
          for (final (i, line) in code(file).split('\n').indexed)
            if (pattern.hasMatch(line)) '${file.path}:${i + 1}: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  }

  test('the Add card page and its switch are gone', () {
    expect(
      File(
        'lib/features/payments/presentation/add_card_page.dart',
      ).existsSync(),
      isFalse,
    );
    expect(
      File(
        'lib/features/payments/application/card_entry_policy.dart',
      ).existsSync(),
      isFalse,
    );
    final lib = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    final uses = [
      for (final file in lib)
        if (RegExp(r'\b(AddCardPage|CardEntryPolicy)\b').hasMatch(code(file)))
          file.path,
    ];
    expect(uses, isEmpty, reason: uses.join('\n'));
  });
}
