import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// Job 15 (owner 2026-12-22, no postal code on Add card): the iPhone part of
/// flutter_stripe is our copy, packages/stripe_ios = stripe_ios 11.5.0 from
/// pub.dev with two lines changed in one Swift file. Red when flutter_stripe
/// moves (the copy would silently stay old) or when the copy differs in any
/// other way.
void main() {
  const copy = 'packages/stripe_ios';
  const changedFile =
      'ios/stripe_ios/Sources/stripe_ios/Stripe Sdk/CardFormView.swift';

  /// Ours → as published.
  const changes = {
    '@_spi(STP) import StripePaymentsUI\n': '',
    'STPCardFormView(billingAddressCollection: .automatic, style: style, '
            'postalCodeRequirement: .upe)':
        'STPCardFormView(style: style)',
  };

  test('flutter_stripe is still 11.5.0 and uses the copy', () {
    final lock = File('pubspec.lock').readAsStringSync();
    String entry(String name) =>
        RegExp('\n  $name:\n(?:    .*\n)+').firstMatch(lock)!.group(0)!;
    expect(entry('flutter_stripe'), contains('version: "11.5.0"'));
    expect(entry('stripe_ios'), contains('version: "11.5.0"'));
    expect(entry('stripe_ios'), contains('path: "$copy"'));
  });

  test('the copy is stripe_ios 11.5.0 with only our change', () {
    final published = {
      for (final line in File(
        'test/payments/add_card/stripe_ios_11_5_0.sha256',
      ).readAsLinesSync())
        line.substring(66): line.substring(0, 64),
    };
    final found = <String, String>{};
    for (final file in Directory(copy).listSync(recursive: true)) {
      if (file is! File) continue;
      final path = file.path.replaceAll(r'\', '/').substring('$copy/'.length);
      // Written by the tools, never committed.
      if (path.startsWith('.dart_tool/') || path == 'pubspec.lock') continue;
      var bytes = file.readAsBytesSync().toList();
      if (path == changedFile) {
        var text = utf8.decode(bytes);
        for (final MapEntry(key: ours, value: theirs) in changes.entries) {
          expect(ours.allMatches(text), hasLength(1), reason: ours);
          text = text.replaceFirst(ours, theirs);
        }
        bytes = utf8.encode(text);
      }
      found[path] = sha256.convert(bytes).toString();
    }
    expect(found, published);
  });

  test('stripe-ios is pinned to the version that was read (24.7.0)', () {
    expect(
      File('$copy/ios/stripe_ios/Package.swift').readAsStringSync(),
      contains('stripe-ios-spm", exact: "24.7.0"'),
    );
  });
}
