import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// Job 15 (owner 2026-12-22, no postal code on Add card): the iPhone part of
/// flutter_stripe is our copy, packages/stripe_ios = stripe_ios 11.5.0 from
/// pub.dev with two Swift files changed (no postal code; the form's height). Red when flutter_stripe
/// moves (the copy would silently stay old) or when the copy differs in any
/// other way.
void main() {
  const copy = 'packages/stripe_ios';
  const source = 'ios/stripe_ios/Sources/stripe_ios';

  /// The two changed files: ours → as published.
  const changes = {
    '$source/Stripe Sdk/CardFormView.swift': {
      '@_spi(STP) import StripePaymentsUI\n': '',
      'STPCardFormView(billingAddressCollection: .automatic, style: style, '
              'postalCodeRequirement: .upe)':
          'STPCardFormView(style: style)',
      'UIView, STPCardFormViewDelegate, STPCardFormViewInternalDelegate {':
          'UIView, STPCardFormViewDelegate {',
      _heightInView: '',
    },
    '$source/CardFormFactory.swift': {_heightInFactory: ''},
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
      if (changes[path] case final edits?) {
        var text = utf8.decode(bytes);
        for (final MapEntry(key: ours, value: theirs) in edits.entries) {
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

const _heightInView = '''
        reportHeight()
    }
    
    // Movera (job 15): the height Stripe's form needs now, told to the app
    // when it changes (the postal code row comes and goes with the country,
    // the rows grow with the iPhone's text size). Never the card's contents.
    var onFormHeight: ((CGFloat) -> Void)?
    private var reportedHeight: CGFloat = 0
    
    private func reportHeight() {
        guard let onFormHeight = onFormHeight, let cardForm = cardForm, bounds.width > 0 else {
            return
        }
        let needed = ceil(cardForm.systemLayoutSizeFitting(
            CGSize(width: bounds.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height)
        guard needed >= 100, needed <= 600, needed != reportedHeight else { return }
        reportedHeight = needed
        onFormHeight(needed)
    }
    
    // Called before the postal code row has come or gone: measured after it.
    func cardFormView(_ form: STPCardFormView, didUpdateSelectedCountry countryCode: String?) {
        DispatchQueue.main.async { [weak self] in self?.reportHeight() }
    }
    
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        setNeedsLayout()
''';

const _heightInFactory = '''
        // Movera (job 15): the height the form needs, on our own channel.
        let heightChannel = FlutterMethodChannel(name: "movera/card_form_height",
                                                 binaryMessenger: messenger)
        cardForm.onFormHeight = { height in
            heightChannel.invokeMethod("height", arguments: Double(height))
        }
''';
