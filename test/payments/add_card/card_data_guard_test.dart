import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Payment screens D-3 (Fable answer 2 + rule): no card number ever passes
/// through Movera code or logs. Stripe's own field holds the number; the app
/// reads only `complete`; the server gets only the pm_ id. Comments ignored.
void main() {
  String code(File file) => file
      .readAsLinesSync()
      .map((line) {
        final i = line.indexOf('//');
        return i < 0 ? line : line.substring(0, i);
      })
      .join('\n');

  final lib = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  List<String> hits(Iterable<File> files, RegExp pattern) => [
    for (final file in files)
      for (final (i, line) in code(file).split('\n').indexed)
        if (pattern.hasMatch(line)) '${file.path}:${i + 1}: ${line.trim()}',
  ];

  test('nothing in lib asks Stripe for the full card', () {
    final found = hits(
      lib,
      RegExp(
        r'dangerouslyGetFullCardDetails|dangerouslyUpdateFullCardDetails|'
        r'\bCardDetails\s*\(',
      ),
    );
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('no card number or CVC read in the payment code', () {
    final payments = lib.where(
      (f) =>
          f.path.startsWith('lib/features/payments/') ||
          f.path.startsWith('lib/features/fee_payment/'),
    );
    final found = hits(payments, RegExp(r'\.(number|cvc|expiryMonth)\b'));
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('only the known files import flutter_stripe', () {
    const allowed = {
      'lib/features/fee_payment/data/stripe_fee_payment_sheet.dart',
      'lib/features/payments/data/stripe_card_setup.dart',
      'lib/features/payments/presentation/add_card/card_input_slot.dart',
      // P3 (#810): the 3-D Secure helper of D-4 / Pay now.
      'lib/features/payments/data/card_action_confirmer.dart',
      // W1/W2: the Apple Pay / Google Pay sheet (pm_ id only, no card data).
      'lib/features/payments/data/platform_pay_sheet.dart',
      // W3: asks the phone whether the wallet is set up (no card data).
      'lib/features/payments/data/platform_pay_available.dart',
      // The one place that sets Stripe up: key, merchant id and the way back
      // from the bank app (no card data).
      'lib/features/payments/data/stripe_settings.dart',
    };
    final importers = [
      for (final file in lib)
        if (code(file).contains('package:flutter_stripe/')) file.path,
    ];
    expect(importers.where((p) => !allowed.contains(p)), isEmpty);
  });

  test('the card field hands over only `complete`', () {
    final slot = code(
      File('lib/features/payments/presentation/add_card/card_input_slot.dart'),
    );
    final reads = RegExp(r'details\??\.(\w+)').allMatches(slot);
    expect(reads, isNotEmpty);
    expect({for (final m in reads) m.group(1)}, {'complete'});
  });

  final addCardFiles = [
    for (final path in [
      'lib/features/payments/application/add_card_controller.dart',
      'lib/features/payments/data/card_setup_repository.dart',
      'lib/features/payments/data/stripe_card_setup.dart',
    ])
      File(path),
    ...Directory(
      'lib/features/payments/presentation/add_card',
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.dart')),
  ];

  test('Add card code never prints', () {
    final found = hits(addCardFiles, RegExp(r'\b(print|debugPrint)\s*\('));
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test(
    'no log line of Add card names the secret, the key, the intent or the pm_ id',
    () {
      final calls = <String>[
        for (final file in addCardFiles)
          for (final m in RegExp(
            r'AppLog\.\w+\(([\s\S]*?)\);',
          ).allMatches(code(file)))
            '${file.path}: ${m.group(1)}',
      ];
      expect(calls, isNotEmpty, reason: 'the failures are logged');
      final secret = RegExp(
        r'clientSecret|publishableKey|paymentMethodId|setupIntentId|intent|'
        r'pm_|\$error\b|error\.message|\.message',
      );
      final found = calls.where(secret.hasMatch).toList();
      expect(found, isEmpty, reason: found.join('\n'));
    },
  );

  test('the server gets the pm_ id only in the POST body', () {
    final repo = code(
      File('lib/features/payments/data/card_setup_repository.dart'),
    );
    expect(
      RegExp(
        r"body:\s*\{\s*'paymentMethodId': paymentMethodId,\s*"
        r"'consent': true,\s*"
        r"if \(setupIntentId\?\.isNotEmpty \?\? false\)\s*'setupIntentId': setupIntentId,\s*\}",
      ).hasMatch(repo),
      isTrue,
    );
    // Never in a path or a query.
    expect(repo, isNot(contains(r'$paymentMethodId')));
  });
}
