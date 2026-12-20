import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Runner.entitlements carries the Apple Pay merchant id', () {
    final text = File('ios/Runner/Runner.entitlements').readAsStringSync();
    final match = RegExp(
      r'<key>com\.apple\.developer\.in-app-payments</key>\s*<array>([\s\S]*?)</array>',
    ).firstMatch(text);
    expect(match, isNotNull);
    expect(
      match!.group(1),
      contains('<string>merchant.com.movera.rider</string>'),
    );
    expect(text, contains('aps-environment'));
    expect(text, contains('com.apple.developer.applesignin'));
  });
}
