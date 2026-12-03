import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';

/// Owner 2026-12-03 "Yes, build it" (plan/screens-2026-12-03-cards/video,
/// the RIGHT "New" side): the card follows the finger, a short spring
/// finishes, no blur/tilt, nothing drawn above the stack top, pictures
/// decoded once. The resting frames (t=0, t=1) stay as today.
/// Written first: fails on rider main 94d118b.

// A 1x1 PNG as an admin data-URL picture.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

List<SearchingCardSettings> _cards({bool dataImage = false}) => [
  for (final c in const SearchingSheetSettings().shown)
    SearchingCardSettings(
      id: c.id,
      image: dataImage ? 'data:image/png;base64,$_png' : null,
      title: c.title,
      text: c.text,
      button: c.button,
    ),
];

Widget _app(Widget child, {ValueChanged<double>? onSheetDrag}) => MaterialApp(
  home: Scaffold(
    // Stands in for the bottom sheet's vertical drag.
    body: GestureDetector(
      onVerticalDragUpdate: (d) => onSheetDrag?.call(d.delta.dy),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 100, 16, 16),
        child: Align(alignment: Alignment.topCenter, child: child),
      ),
    ),
  ),
);

final _stack = find.byKey(const ValueKey('searching-card-stack'));
Finder _card(String id) => find.byKey(ValueKey('searching-card-$id'));

Future<GlobalKey<SearchingCardStackState>> _pump(
  WidgetTester tester, {
  bool dataImage = false,
  ValueChanged<double>? onSheetDrag,
}) async {
  final key = GlobalKey<SearchingCardStackState>();
  await tester.pumpWidget(
    _app(
      SearchingCardStack(
        key: key,
        cards: _cards(dataImage: dataImage),
        lang: 'sv',
        autoAdvanceSeconds: 0,
        onAction: (_) {},
      ),
      onSheetDrag: onSheetDrag,
    ),
  );
  await tester.pump();
  return key;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the card follows the finger before release', (tester) async {
    await _pump(tester);
    final before = tester.getRect(_card('safety'));
    final g = await tester.startGesture(tester.getCenter(_stack));
    await g.moveBy(const Offset(-10, 0));
    await g.moveBy(const Offset(-50, 0));
    await tester.pump();
    final during = tester.getRect(_card('safety'));
    expect(
      during.left,
      lessThan(before.left - 10),
      reason: 'the front card moves left with the finger while dragging',
    );
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'spring: a long drag changes within ~400 ms, short springs back',
    (tester) async {
      final key = await _pump(tester);
      final g = await tester.startGesture(tester.getCenter(_stack));
      await g.moveBy(const Offset(-20, 0));
      await g.moveBy(const Offset(-60, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await g.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        key.currentState!.index,
        1,
        reason: 'spring done well before 750 ms',
      );
      await tester.pumpAndSettle();

      final s = await tester.startGesture(tester.getCenter(_stack));
      await s.moveBy(const Offset(-10, 0));
      await s.moveBy(const Offset(-8, 0));
      await tester.pump(const Duration(milliseconds: 500));
      await s.up();
      await tester.pumpAndSettle();
      expect(key.currentState!.index, 1, reason: 'short drag springs back');
      expect(
        tester.getRect(_card('payment')).left,
        tester.getRect(_stack).left,
      );
    },
  );

  testWidgets('a vertical drag on the cards moves the sheet, not the cards', (
    tester,
  ) async {
    var sheet = 0.0;
    final key = await _pump(tester, onSheetDrag: (dy) => sheet += dy);
    await tester.drag(_stack, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(sheet, greaterThan(250), reason: 'the sheet got the drag');
    expect(key.currentState!.index, 0, reason: 'cards did not change');
    await tester.drag(_stack, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 0);
    // A horizontal swipe changes the card.
    await tester.drag(_stack, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 1);
    await tester.drag(_stack, const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 0);
  });

  testWidgets('swipe is off while swipeBlocked is true (game round)', (
    tester,
  ) async {
    final blocked = ValueNotifier(true);
    final key = GlobalKey<SearchingCardStackState>();
    await tester.pumpWidget(
      _app(
        SearchingCardStack(
          key: key,
          cards: _cards(),
          lang: 'sv',
          autoAdvanceSeconds: 0,
          swipeBlocked: blocked,
          onAction: (_) {},
        ),
      ),
    );
    await tester.drag(_stack, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 0, reason: 'blocked: no swipe');
    blocked.value = false;
    await tester.pump();
    await tester.drag(_stack, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 1);
  });

  testWidgets('no blur and no tilt during the swipe', (tester) async {
    final key = await _pump(tester);
    for (final v in [0.1, 0.3, 0.5, 0.8]) {
      key.currentState!.showTransition(v);
      await tester.pump();
      expect(
        find.descendant(of: _stack, matching: find.byType(ImageFiltered)),
        findsNothing,
        reason: 'no blur at t=$v',
      );
      for (final t in tester.widgetList<Transform>(
        find.descendant(of: _stack, matching: find.byType(Transform)),
      )) {
        final m = t.transform;
        expect(
          m.entry(1, 2).abs() + m.entry(2, 1).abs(),
          lessThan(1e-9),
          reason: 'no rotateX at t=$v',
        );
        expect(m.entry(3, 2), 0, reason: 'no 3D perspective at t=$v');
      }
    }
  });

  testWidgets('the old card is clipped at the stack top and sides', (
    tester,
  ) async {
    final key = await _pump(tester);
    final stackTop = tester.getRect(_stack).top;
    for (final v in [0.2, 0.5, 0.8]) {
      key.currentState!.showTransition(v);
      await tester.pump();
      if (_card('safety').evaluate().isEmpty) continue;
      // Walk up from the old card to the stack: a top clip must sit between.
      RenderObject? r = tester.renderObject(_card('safety'));
      final stackBox = tester.renderObject(_stack);
      double? clipTop;
      double? clipLeft;
      while (r != null && r != stackBox) {
        if (r is RenderClipRect) {
          final clip = r.clipper?.getClip(r.size) ?? Offset.zero & r.size;
          clipTop = r.localToGlobal(clip.topLeft).dy;
          clipLeft = r.localToGlobal(clip.topLeft).dx;
        }
        r = r.parent;
      }
      expect(clipTop, isNotNull, reason: 'stack clipped at t=$v');
      expect(clipTop, greaterThanOrEqualTo(stackTop - 0.5));
      expect(clipLeft, greaterThanOrEqualTo(tester.getRect(_stack).left - 0.5));
    }
  });

  testWidgets('an admin picture is decoded once across many frames', (
    tester,
  ) async {
    final key = await _pump(tester, dataImage: true);
    final seen = <String, Set<int>>{};
    void collect() {
      for (final img in tester.widgetList<Image>(find.byType(Image))) {
        final p = img.image;
        if (p is MemoryImage) {
          seen
              .putIfAbsent(base64Encode(p.bytes), () => {})
              .add(identityHashCode(p.bytes));
        }
      }
    }

    collect();
    for (var i = 1; i <= 12; i++) {
      key.currentState!.showTransition(i / 13);
      await tester.pump();
      collect();
    }
    expect(seen, isNotEmpty);
    for (final s in seen.values) {
      expect(s, hasLength(1), reason: 'same decoded bytes every frame');
    }
  });

  testWidgets('resting frames t=0 and t=1 look like today', (tester) async {
    final key = await _pump(tester);
    final box = tester.getRect(_stack);
    Rect front(String id) => tester.getRect(_card(id));
    void restingPair(String frontId, String peekId) {
      final f = front(frontId);
      expect(f.top, box.top);
      expect(f.height, 360);
      final p = front(peekId);
      // Peek: 94 %, centred, 14 px lower.
      expect(p.height, closeTo(360 * 0.94, 0.01));
      expect(p.center.dy, closeTo(f.center.dy + 14, 0.01));
      expect(
        find.descendant(of: _stack, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
    }

    restingPair('safety', 'payment');
    key.currentState!.go(1);
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 1);
    restingPair('payment', 'places');
  });
}
