import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/price_shimmer.dart';
import 'package:movera_rider/shared/widgets/rolling_digits.dart';

/// Rider job 7 idea 1 (price animation, mockup 2026-12-04 section 1): the
/// price digits roll in from below, right digit first, 420 ms; only the
/// digits that change move; reduce motion is a plain crossfade.
void main() {
  const style = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
  final rollKey = GlobalKey();

  Widget host(String? text, {bool reduce = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topRight,
          child: text == null
              ? const SizedBox()
              : RollingDigits(key: rollKey, text: text, style: style),
        ),
      ),
    ),
  );

  List<RollingDigitSlot> slots(WidgetTester tester) => tester
      .widgetList<RollingDigitSlot>(find.byType(RollingDigitSlot))
      .toList();

  Size size(WidgetTester tester) => tester.getSize(find.byKey(rollKey));

  testWidgets('first value: every digit rolls in and settles by 420 ms', (
    tester,
  ) async {
    await tester.pumpWidget(host('287 kr'));
    final moving = slots(tester).where((s) => s.moving).toList();
    expect(moving.map((s) => s.to).toList()..sort(), ['2', '7', '8']);
    expect(moving.every((s) => s.from == ''), isTrue);
    // The roll's clock starts on the frame after the value arrives.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    // At 420 ms every digit is in its place...
    expect(slots(tester).every((s) => s.progress == 1), isTrue);
    // ...and the next frame shows the plain text.
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(RollingDigitSlot), findsNothing);
    expect(find.text('287 kr'), findsOneWidget);
  });

  testWidgets('287 -> 311: only the changed digits move', (tester) async {
    await tester.pumpWidget(host('287 kr'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(host('311 kr'));
    await tester.pump(const Duration(milliseconds: 100));
    final all = slots(tester);
    final moving = all.where((s) => s.moving).map((s) => '${s.from}${s.to}');
    expect(moving.toSet(), {'23', '81', '71'});
    // The space and the currency stand still.
    expect(all.where((s) => !s.moving).map((s) => s.to).toList(), [
      ' ',
      'k',
      'r',
    ]);
    await tester.pumpAndSettle();
    expect(find.text('311 kr'), findsOneWidget);
  });

  testWidgets('95 -> 105: no overflow, the width moves smoothly', (
    tester,
  ) async {
    await tester.pumpWidget(host('95 kr'));
    await tester.pumpAndSettle();
    final before = size(tester).width;
    await tester.pumpWidget(host('105 kr'));
    final widths = <double>[];
    for (var i = 0; i < 7; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      widths.add(size(tester).width);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    final after = size(tester).width;
    expect(after, greaterThan(before));
    expect(widths.any((w) => w > before + 0.5 && w < after - 0.5), isTrue);
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], greaterThanOrEqualTo(widths[i - 1] - 0.01));
    }
    expect(find.text('105 kr'), findsOneWidget);
  });

  testWidgets('a new value mid-roll retargets without restarting', (
    tester,
  ) async {
    await tester.pumpWidget(host('287 kr'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(host('311 kr'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(host('319 kr'));
    // A restart would need another 420 ms; the roll ends on time.
    await tester.pump(const Duration(milliseconds: 230));
    expect(find.byType(RollingDigitSlot), findsNothing);
    expect(find.text('319 kr'), findsOneWidget);
  });

  testWidgets('reduce motion: a plain crossfade, no rolling digits', (
    tester,
  ) async {
    await tester.pumpWidget(host('287 kr', reduce: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(host('311 kr', reduce: true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(RollingDigitSlot), findsNothing);
    expect(find.byType(FadeTransition), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('311 kr'), findsOneWidget);
  });

  testWidgets('semantics read the final text from the first frame', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host('287 kr'));
    expect(find.bySemanticsLabel('287 kr'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pumpWidget(host('311 kr'));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.bySemanticsLabel('311 kr'), findsOneWidget);
    expect(find.bySemanticsLabel('287 kr'), findsNothing);
    handle.dispose();
  });

  testWidgets('the height never changes', (tester) async {
    await tester.pumpWidget(host('95 kr'));
    final height = size(tester).height;
    expect(height, greaterThan(0));
    for (final next in ['95 kr', '105 kr', '1 250 kr', '7 kr']) {
      await tester.pumpWidget(host(next));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        expect(size(tester).height, height);
      }
    }
  });

  group('PriceShimmer', () {
    Widget shimmer({bool reduce = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: const Scaffold(
          body: Center(child: PriceShimmer(width: 64, height: 22)),
        ),
      ),
    );

    testWidgets('a grey pill of the given size, hidden from semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(shimmer());
      expect(tester.getSize(find.byType(PriceShimmer)), const Size(64, 22));
      expect(
        find.descendant(
          of: find.byType(PriceShimmer),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      // It sweeps: frames keep coming.
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.hasScheduledFrame, isTrue);
      handle.dispose();
    });

    testWidgets('static with reduce motion', (tester) async {
      await tester.pumpWidget(shimmer(reduce: true));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
