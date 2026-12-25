import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/paying_as_card.dart';

/// Owner 2026-12-25, animation A of payment-switch-four.mp4: "Okay, I pick
/// A, the first one. A."
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(
    WidgetTester tester, {
    double text = 1,
    bool still = false,
    double width = 390,
    bool business = true,
  }) async {
    tester.view
      ..physicalSize = Size(width, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = business;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 700),
            textScaler: TextScaler.linear(text),
            disableAnimations: still,
          ),
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => Column(
                children: [
                  PayingAsCard(
                    business: now,
                    onSwitch: () => set(() => now = !now),
                  ),
                  const Text('UNDER'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  final button = find.byKey(const ValueKey('paying-as-switch'));
  final change = find.descendant(of: button, matching: find.text('Switch'));
  Finder small(String word) =>
      find.descendant(of: button, matching: find.text(word));
  double y(WidgetTester tester, Finder of) => tester.getCenter(of).dy;

  testWidgets('Switch and the word change places and stay', (tester) async {
    await pump(tester);
    final under = tester.getTopLeft(find.text('UNDER'));
    final area = tester.getSize(button);
    final top = tester.getTopRight(change);
    final bottom = tester.getBottomRight(small('Personal'));
    expect(y(tester, change), lessThan(y(tester, small('Personal'))));
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // On their way both words are there; nothing around them moves.
    expect(small('Personal'), findsOneWidget);
    expect(small('Business'), findsOneWidget);
    expect(tester.getTopLeft(find.text('UNDER')), under);
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pump();
    expect(small('Personal'), findsNothing);
    expect(y(tester, change), greaterThan(y(tester, small('Business'))));
    // Exactly in each other's place.
    expect(tester.getBottomRight(change).dy, closeTo(bottom.dy, .5));
    expect(tester.getTopRight(small('Business')).dy, closeTo(top.dy, .5));
    // They stay until the next touch, which goes back.
    await tester.pump(const Duration(seconds: 5));
    expect(y(tester, change), greaterThan(y(tester, small('Business'))));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(y(tester, change), lessThan(y(tester, small('Personal'))));
    expect(tester.getTopRight(change), top);
    expect(tester.getSize(button), area);
    expect(tester.getTopLeft(find.text('UNDER')), under);
  });

  testWidgets('the touch area is at least 44 high in both states', (
    tester,
  ) async {
    await pump(tester);
    for (var i = 0; i < 2; i++) {
      expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
      // Both words are inside it.
      final area = tester.getRect(button).inflate(.5);
      for (final part in [change, small(i == 0 ? 'Personal' : 'Business')]) {
        final rect = tester.getRect(part);
        expect(area.contains(rect.topLeft), isTrue);
        expect(area.contains(rect.bottomRight), isTrue);
      }
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a touch while it moves goes back the same way', (tester) async {
    await pump(tester);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final at = y(tester, change);
    await tester.tap(button);
    await tester.pump();
    expect(y(tester, change), closeTo(at, 1.5));
    await tester.pumpAndSettle();
    expect(y(tester, change), lessThan(y(tester, small('Personal'))));
    // And the next touch moves as the first one.
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(y(tester, change), greaterThan(y(tester, small('Business'))));
  });

  testWidgets('a screen reader: one button, the same in both places', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(
      tester.getSemantics(button),
      isSemantics(label: 'Switch to Personal', isButton: true),
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(button),
      isSemantics(label: 'Switch to Business', isButton: true),
    );
    expect(find.bySemanticsLabel('Switch'), findsNothing);
    handle.dispose();
  });

  testWidgets('reduce motion: the words change, nothing moves', (tester) async {
    await pump(tester, still: true);
    final at = tester.getTopRight(change);
    await tester.tap(button);
    await tester.pump();
    expect(small('Personal'), findsNothing);
    expect(small('Business'), findsOneWidget);
    expect(tester.getTopRight(change), at);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('large text: a calm change without places', (tester) async {
    await pump(tester, text: 2, width: 320);
    final at = y(tester, change);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(y(tester, change), at);
    await tester.pumpAndSettle();
    expect(y(tester, change), at);
    expect(small('Business'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one small vibration', (tester) async {
    final felt = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await pump(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(felt, ['HapticFeedbackType.lightImpact']);
  });

  testWidgets('the page reads the profile: no movement, Switch on top', (
    tester,
  ) async {
    Widget card(bool business) => MaterialApp(
      home: Scaffold(
        body: PayingAsCard(business: business, onSwitch: () {}),
      ),
    );
    await tester.pumpWidget(card(false));
    await tester.pumpWidget(card(true));
    expect(tester.hasRunningAnimations, isFalse);
    expect(y(tester, change), lessThan(y(tester, small('Personal'))));
  });
}
