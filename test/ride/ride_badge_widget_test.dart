import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_badge.dart';

/// R-3a: the badge pill / frame-edge widget (R6 reduce motion, fixed
/// height, spoken word from the first frame).
Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(
      body: Align(alignment: Alignment.topLeft, child: child),
    ),
  ),
);

const _key = ValueKey('badge-under-test');

double _width(WidgetTester tester) => tester.getSize(find.byKey(_key)).width;

double _height(WidgetTester tester) => tester.getSize(find.byKey(_key)).height;

void main() {
  testWidgets('badge_widget_close_left_after_1600ms_test', (tester) async {
    await tester.pumpWidget(
      _host(
        const RideBadge(
          key: _key,
          word: 'FASTER',
          colour: Color(0xFF2563EB),
          always: false,
        ),
      ),
    );
    final open = _width(tester);
    expect(open, greaterThan(0));
    final left = tester.getTopLeft(find.byKey(_key)).dx;
    await tester.pump(const Duration(milliseconds: 1590));
    expect(_width(tester), open, reason: 'still held at 1.59 s');
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 200));
    final mid = _width(tester);
    expect(mid, lessThan(open));
    expect(mid, greaterThan(0));
    // Closes towards the left: the left edge stays put.
    expect(tester.getTopLeft(find.byKey(_key)).dx, left);
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(_width(tester), 0);
    expect(RideBadge.hold, const Duration(milliseconds: 1600));
    expect(RideBadge.close, const Duration(milliseconds: 450));
  });

  testWidgets('badge_always_stays_open_test', (tester) async {
    await tester.pumpWidget(
      _host(
        const RideBadge(
          key: _key,
          word: 'RECOMMENDED',
          colour: Color(0xFF2563EB),
          always: true,
          variant: RideBadgeVariant.edge,
        ),
      ),
    );
    final open = _width(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(_width(tester), open);
  });

  testWidgets('badge_widget_reduce_motion_static_test', (tester) async {
    await tester.pumpWidget(
      _host(
        const RideBadge(
          key: _key,
          word: 'FASTER',
          colour: Color(0xFF2563EB),
          always: false,
        ),
        reduceMotion: true,
      ),
    );
    final open = _width(tester);
    expect(open, greaterThan(0));
    await tester.pump(const Duration(seconds: 3));
    expect(_width(tester), open);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('badge_semantics_first_frame_test', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        const RideBadge(
          key: _key,
          word: 'FASTER',
          colour: Color(0xFF2563EB),
          always: false,
        ),
      ),
    );
    expect(find.bySemanticsLabel('FASTER'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1800));
    expect(find.bySemanticsLabel('FASTER'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('FASTER'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('badge_widget_never_changes_height_test', (tester) async {
    for (final variant in RideBadgeVariant.values) {
      await tester.pumpWidget(
        _host(
          RideBadge(
            key: _key,
            word: 'VOITURE TRÈS SPACIEUSE !',
            colour: const Color(0xFFF2F2F2),
            always: false,
            variant: variant,
          ),
        ),
      );
      final heights = <double>{_height(tester)};
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        heights.add(_height(tester));
      }
      // Exact-v2 mockup (owner after TestFlight 92): the frame-edge badge
      // is 15 pt tall (was 20, like the pill); each keeps one height.
      // New rider design (owner 2027-01-02): the line badge is 19.
      expect(heights, {
        switch (variant) {
          RideBadgeVariant.edge => RideBadge.edgeHeight,
          RideBadgeVariant.line => RideBadge.lineHeight,
          _ => RideBadge.height,
        },
      });
    }
    expect(RideBadge.height, 20);
    expect(RideBadge.edgeHeight, 15);
    expect(RideBadge.lineHeight, 19);
  });

  testWidgets('badge_outline_drawn_in_ink_when_low_contrast', (tester) async {
    await tester.pumpWidget(
      _host(
        const RideBadge(
          key: _key,
          word: 'NEW',
          colour: Color(0xFFF2F2F2),
          always: true,
        ),
      ),
    );
    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byKey(_key),
        matching: find.byKey(const ValueKey('ride-badge-body')),
      ),
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.border, isNotNull);
    expect((decoration.border! as Border).top.color, const Color(0xFF000000));
    final text = tester.widget<Text>(find.text('NEW'));
    expect(text.style!.color, const Color(0xFF000000));
  });
}
