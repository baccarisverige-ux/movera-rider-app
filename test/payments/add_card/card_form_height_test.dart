import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_input_slot.dart';

/// Job 15: the iPhone says how tall Stripe's form is; the field follows.
void main() {
  const field = ValueKey('field');

  Future<void> say(WidgetTester tester, Object? height) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      CardFormHeight.channel.name,
      CardFormHeight.channel.codec.encodeMethodCall(
        MethodCall('height', height),
      ),
      (_) {},
    );
    await tester.pump();
  }

  Widget form(Key? key) => MaterialApp(
    home: Align(
      alignment: Alignment.topCenter,
      child: CardFormHeight(
        key: key,
        child: const SizedBox.expand(key: field),
      ),
    ),
  );

  double height(WidgetTester tester) =>
      tester.getSize(find.byKey(field)).height;

  testWidgets('192 until the first measure, then what the iPhone says', (
    tester,
  ) async {
    await tester.pumpWidget(form(null));
    expect(height(tester), 192);
    await say(tester, 143.0); // three rows
    expect(height(tester), 143);
    await say(tester, 184.0); // US: the postal code row
    expect(height(tester), 184);
    await say(tester, 143.0);
    expect(height(tester), 143);
  });

  testWidgets('a height that cannot be right changes nothing', (tester) async {
    await tester.pumpWidget(form(null));
    for (final wrong in [0.0, -5.0, 99.0, 601.0, double.nan, null, 'x']) {
      await say(tester, wrong);
      expect(height(tester), 192, reason: '$wrong');
    }
  });

  testWidgets('a new field listens, also after the old one is gone', (
    tester,
  ) async {
    await tester.pumpWidget(form(const ValueKey(1)));
    await tester.pumpWidget(form(const ValueKey(2)));
    await say(tester, 150.0);
    expect(height(tester), 150);
    await tester.pumpWidget(const SizedBox());
    await say(tester, 160.0);
    expect(tester.takeException(), isNull);
  });

  // Safari on an iPhone also counts as iOS, but has no iPhone form: no
  // measured height there, and no error line of Stripe's under the rows.
  testWidgets('only the iPhone app has the measured form, never the web', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    );
    Widget card({required bool web}) =>
        stripeCardInput(context, (_) {}, web: web);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final app = card(web: false), safari = card(web: true);
    final gaps = [
      for (final web in [false, true]) gapUnderCardInput(false, web: web),
    ];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final android = card(web: false);
    debugDefaultTargetPlatformOverride = null;

    expect(app, isA<CardFormHeight>());
    expect(safari, isNot(isA<CardFormHeight>()));
    expect(android, isNot(isA<CardFormHeight>()));
    expect(gaps, [20 - cardInputErrorLine, 20]);
  });
}
