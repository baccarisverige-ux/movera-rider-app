import 'dart:convert';
import 'dart:ui' as ui;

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

  testWidgets('the old card is clipped at the stack top', (tester) async {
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
      while (r != null && r != stackBox) {
        if (r is RenderClipRect) {
          final clip = r.clipper?.getClip(r.size) ?? Offset.zero & r.size;
          clipTop = r.localToGlobal(clip.topLeft).dy;
        }
        r = r.parent;
      }
      expect(clipTop, isNotNull, reason: 'stack clipped at t=$v');
      expect(clipTop, greaterThanOrEqualTo(stackTop - 0.5));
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

  testWidgets('mostly-vertical diagonal drags move the sheet (scroll view)', (
    tester,
  ) async {
    final key = GlobalKey<SearchingCardStackState>();
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          // Like the real sheets: the cards live in a vertical scroll view.
          body: SingleChildScrollView(
            controller: scroll,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 300, 16, 900),
              child: SearchingCardStack(
                key: key,
                cards: _cards(),
                lang: 'sv',
                autoAdvanceSeconds: 0,
                onAction: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    for (final d in const [
      Offset(-10, -17),
      Offset(10, 17),
      Offset(-25, -50),
      Offset(-20, -60),
      Offset(-30, -52), // 30 degrees off vertical
    ]) {
      scroll.jumpTo(150);
      await tester.pump();
      // Also fast (a flick).
      for (final fast in [false, true]) {
        scroll.jumpTo(150);
        await tester.pump();
        final g = await tester.startGesture(tester.getCenter(_stack));
        await g.moveBy(d, timeStamp: Duration.zero);
        await g.moveBy(d, timeStamp: Duration(milliseconds: fast ? 8 : 60));
        await g.up();
        await tester.pumpAndSettle();
        expect(
          scroll.offset,
          isNot(150),
          reason: 'sheet moved for $d (fast $fast)',
        );
        expect(key.currentState!.index, 0, reason: 'cards kept for $d');
      }
    }
    // A horizontal swipe still changes the card inside the scroll view.
    scroll.jumpTo(150);
    await tester.pump();
    await tester.drag(_stack, const Offset(-150, 10));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 1);
  });

  testWidgets('the front card shadow is soft at the sides (not cut)', (
    tester,
  ) async {
    // flutter_test turns BoxShadow into a hard edge by default; the real
    // (blurred) shadow is what this test is about.
    debugDisableShadows = false;
    const boundary = ValueKey('shot');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(60),
                width: 400,
                child: SearchingCardStack(
                  cards: _cards(),
                  lang: 'sv',
                  autoAdvanceSeconds: 0,
                  onAction: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final card = tester.getRect(_card('safety'));
    final origin = tester.getTopLeft(find.byKey(boundary));
    final bytes = await tester.runAsync(() async {
      final ro =
          tester.renderObject(find.byKey(boundary)) as RenderRepaintBoundary;
      final img = await ro.toImage();
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    debugDisableShadows = true;
    final w = (tester.getSize(find.byKey(boundary)).width).round();
    int lum(Offset p) {
      final x = (p.dx - origin.dx).round();
      final y = (p.dy - origin.dy).round();
      final i = (y * w + x) * 4;
      return bytes!.getUint8(i);
    }

    // 8 px outside the left and right edges, low on the card: the shadow.
    final y = card.top + card.height * 0.8;
    expect(
      lum(Offset(card.left - 8, y)),
      lessThan(255),
      reason: 'shadow visible left of the card',
    );
    expect(
      lum(Offset(card.right + 8, y)),
      lessThan(255),
      reason: 'shadow visible right of the card',
    );
  });

  testWidgets('auto-advance does not use up steps while blocked', (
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
          autoAdvanceSeconds: 1,
          swipeBlocked: blocked,
          onAction: (_) {},
        ),
      ),
    );
    // 10 ticks while blocked: nothing moves, no step is used.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 0);
    expect(key.currentState!.autoRunning, isTrue);
    blocked.value = false;
    await tester.pump();
    // Unblocked: the full round of 4 steps, one per tick, back to the first.
    // Watch 5 s in 100 ms steps; the distinct cards in order.
    final seen = <int>[];
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final now = key.currentState!.index;
      if (seen.isEmpty || seen.last != now) seen.add(now);
    }
    expect(seen, [0, 1, 2, 3, 0], reason: 'all 4 steps still to come');
    expect(key.currentState!.autoRunning, isFalse, reason: 'one round only');
  });

  testWidgets('reduce motion: the spring does not bounce past the card', (
    tester,
  ) async {
    final key = GlobalKey<SearchingCardStackState>();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: _app(
          SearchingCardStack(
            key: key,
            cards: _cards(),
            lang: 'sv',
            autoAdvanceSeconds: 0,
            onAction: (_) {},
          ),
        ),
      ),
    );
    final rest = tester.getRect(_stack).left;
    key.currentState!.go(1);
    var minLeft = double.infinity;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (_card('payment').evaluate().isNotEmpty) {
        final r = tester.getRect(_card('payment'));
        if (r.left < minLeft) minLeft = r.left;
      }
    }
    expect(
      minLeft,
      greaterThanOrEqualTo(rest - 0.01),
      reason: 'no overshoot when animations are reduced',
    );
  });

  testWidgets('after a two-finger touch, swipes and sheet drags still work', (
    tester,
  ) async {
    final key = GlobalKey<SearchingCardStackState>();
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 300, 16, 900),
              child: SearchingCardStack(
                key: key,
                cards: _cards(),
                lang: 'sv',
                autoAdvanceSeconds: 0,
                onAction: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    scroll.jumpTo(150);
    await tester.pump();
    var id = 10;
    Future<void> twoFingers(Offset a, Offset b, {bool upFirst = true}) async {
      id += 2;
      final c = tester.getCenter(_stack);
      final g1 = await tester.startGesture(c, pointer: id);
      await g1.moveBy(a / 2);
      final g2 = await tester.startGesture(
        c + const Offset(60, 20),
        pointer: id + 1,
      );
      await g1.moveBy(a / 2);
      await g2.moveBy(b);
      if (upFirst) {
        await g2.up();
        await g1.up();
      } else {
        await g1.up();
        await g2.up();
      }
      await tester.pumpAndSettle();
    }

    // Several two-finger touches: pinch-ish, sideways, mixed.
    await twoFingers(Offset.zero, Offset.zero); // a two-finger tap
    await twoFingers(const Offset(-4, 3), const Offset(5, -2));
    await twoFingers(const Offset(-40, 2), const Offset(0, 50), upFirst: false);
    await twoFingers(const Offset(3, 40), const Offset(-60, 0));
    final idx = key.currentState!.index;

    // A single-finger horizontal swipe changes the card.
    await tester.drag(_stack, const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, (idx + 1) % 4, reason: 'swipe works');

    // A vertical drag moves the sheet and keeps the card.
    final before = key.currentState!.index;
    scroll.jumpTo(150);
    await tester.pump();
    await tester.drag(_stack, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(scroll.offset, isNot(150), reason: 'sheet drag works');
    expect(key.currentState!.index, before);
    // And again with a diagonal (mostly vertical) drag.
    scroll.jumpTo(150);
    await tester.pump();
    await tester.drag(_stack, const Offset(-25, -60));
    await tester.pumpAndSettle();
    expect(scroll.offset, isNot(150));
    expect(key.currentState!.index, before);
  });

  for (final speed in [1000.0, 3000.0]) {
    testWidgets('reduce motion: a fling at $speed px/s does not overshoot', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey<SearchingCardStackState>();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.fromLTRB(16, 100, 16, 0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SearchingCardStack(
                    key: key,
                    cards: _cards(),
                    lang: 'sv',
                    autoAdvanceSeconds: 0,
                    onAction: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final rest = tester.getRect(_stack).left;
      // 60 px left, released at ~1000 px/s (and a harder 3000 px/s flick).
      await tester.fling(_stack, const Offset(-60, 0), speed);
      var minLeft = double.infinity;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (_card('payment').evaluate().isNotEmpty) {
          final r = tester.getRect(_card('payment'));
          if (r.left < minLeft) minLeft = r.left;
        }
      }
      await tester.pumpAndSettle();
      expect(key.currentState!.index, 1);
      expect(
        minLeft,
        greaterThanOrEqualTo(rest - 0.01),
        reason: 'no overshoot past the place with reduce motion',
      );
    });
  }
}
