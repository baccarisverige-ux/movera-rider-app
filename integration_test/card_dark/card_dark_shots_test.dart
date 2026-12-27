import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/features/payments/data/stripe_settings.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_input_slot.dart';

/// Rider 177 (owner 27 Dec, PRIORITY.md T8): on an iPhone in dark mode one
/// could not see what one types in the card box. This shows the app's own
/// card box (Stripe's native form, the style of Add card) on a phone, so the
/// workflow card-dark-shots.yml can take pictures in light and in dark mode:
/// once empty, once after it typed a test card number into the box.
///
/// Only a test key is set (no secret, nothing is sent): Stripe's form draws
/// without the network.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('card box, empty and typed', (tester) async {
    await applyStripeSettings('pk_test_movera_card_dark_shots');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 80, 20, 0),
              child: Builder(
                builder: (context) => stripeCardInput(context, (_) {}),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(tester, 4000);
    await _mark(tester, 'empty');
    // Where to tap: the first row of the box, in logical points (iOS) and
    // in screen pixels (Android).
    final box = tester.getRect(find.byKey(const ValueKey('stripe-card-field')));
    final ratio = tester.view.devicePixelRatio;
    final x = box.left + 80;
    final y = box.top + 24;
    await _mark(
      tester,
      'typed',
      where:
          '${x.round()} ${y.round()} '
          '${(x * ratio).round()} ${(y * ratio).round()}',
    );
  });
}

Future<void> _settle(WidgetTester tester, int ms) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Tells the workflow to act and take a picture now: a marker file in the
/// app's own temporary folder, then waits for its answer (as the APPLEBAR
/// shots do).
Future<void> _mark(WidgetTester tester, String name, {String? where}) async {
  final tmp = Directory.systemTemp.path;
  // ignore: avoid_print
  print('CARD_DARK_MARK $name ${where ?? ''} in $tmp');
  await File('$tmp/card_shot_$name').writeAsString(where ?? name);
  final ack = File('$tmp/card_ack_$name');
  final end = DateTime.now().add(const Duration(minutes: 8));
  while (!ack.existsSync() && DateTime.now().isBefore(end)) {
    await _settle(tester, 300);
  }
  if (!ack.existsSync()) {
    throw StateError('CARD_DARK: no picture taken for $name');
  }
}
