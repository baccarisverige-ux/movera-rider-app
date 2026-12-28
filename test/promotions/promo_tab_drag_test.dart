// Owner 2026-12-13: the tucked OFFERS tab slides up and down the left edge.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _size = Size(402, 874);
const _topLimit = 50.0;
// Default (lowest) top of the tucked tab, and the most it can rise.
const _restTop = 874 / 2 - PromoTab.tabHeight / 2 + 12;
const _maxLift = _restTop - _topLimit;

Future<void> _pump(
  WidgetTester tester, {
  bool reduceMotion = false,
  double? startMiddle,
}) async {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: Stack(
            children: [
              Positioned.fill(
                child: PromoTab(
                  promotion: null,
                  onOpenSearch: () {},
                  topLimit: _topLimit,
                  startMiddle: startMiddle,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

final _tab = find.byKey(const ValueKey('promo-tab'));
PromoTabState _state(WidgetTester t) =>
    t.state<PromoTabState>(find.byType(PromoTab));
double _top(WidgetTester t) => t.getRect(_tab).top;

// The visible part of the tucked tab (it peeks 32 pt out of the edge).
Offset _grip(WidgetTester t) {
  final r = t.getRect(_tab);
  return Offset(r.right - 12, r.center.dy);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 200; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() => PromoTab.sessionLift = 0);
  tearDown(() => PromoTab.sessionLift = 0);

  testWidgets('a drag moves the tucked tab and keeps it tucked', (t) async {
    await _pump(t);
    expect(_top(t), closeTo(_restTop, 0.01));
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, -120),
      const Duration(seconds: 1),
    );
    await t.pump();
    expect(_top(t), closeTo(_restTop - 120, 2));
    expect(_state(t).openness, 0);
    await _settle(t);
    expect(_state(t).openness, 0);
    expect(PromoTab.sessionLift, closeTo(120, 2));
  });

  testWidgets('a drag stops at the top and at the bottom limit', (t) async {
    await _pump(t);
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, -800),
      const Duration(seconds: 2),
    );
    await _settle(t);
    expect(_top(t), closeTo(_topLimit, 0.01));
    expect(_state(t).lift, closeTo(_maxLift, 0.01));
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, 800),
      const Duration(seconds: 2),
    );
    await _settle(t);
    expect(_top(t), closeTo(_restTop, 0.01));
    expect(_state(t).openness, 0);
  });

  testWidgets('the open card ignores a vertical drag', (t) async {
    await _pump(t);
    await t.tapAt(_grip(t));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_state(t).openness, greaterThan(0.9));
    final before = _top(t);
    await t.dragFrom(t.getRect(_tab).center, const Offset(0, -150));
    await t.pump();
    expect(_top(t), before);
    expect(_state(t).lift, 0);
    await _settle(t);
  });

  testWidgets('a flick glides on a little and stays inside', (t) async {
    await _pump(t);
    await t.flingFrom(_grip(t), const Offset(0, -60), 800);
    final atRelease = _state(t).lift;
    await _settle(t);
    final rest = _state(t).lift;
    expect(rest, greaterThan(atRelease + 20));
    expect(rest, lessThanOrEqualTo(_maxLift));
    expect(_state(t).openness, 0);
    // A hard flick stops exactly at the top limit, never past it.
    await t.flingFrom(_grip(t), const Offset(0, -100), 6000);
    for (var i = 0; i < 200; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(_top(t), greaterThanOrEqualTo(_topLimit - 0.01));
    }
    expect(_top(t), closeTo(_topLimit, 0.01));
    // And at the bottom.
    await t.flingFrom(_grip(t), const Offset(0, 100), 6000);
    for (var i = 0; i < 200; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(_top(t), lessThanOrEqualTo(_restTop + 0.01));
    }
    expect(_top(t), closeTo(_restTop, 0.01));
  });

  testWidgets('reduce motion: a flick does not glide', (t) async {
    await _pump(t, reduceMotion: true);
    await t.flingFrom(_grip(t), const Offset(0, -60), 800);
    final atRelease = _state(t).lift;
    await _settle(t);
    expect(_state(t).lift, atRelease);
  });

  testWidgets('a tap still opens it, also after a drag', (t) async {
    await _pump(t);
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, -100),
      const Duration(seconds: 1),
    );
    await t.pump();
    await t.tapAt(_grip(t));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_state(t).openness, greaterThan(0.9));
    await _settle(t);
  });

  testWidgets('owner 2026-12-25: it starts at the given place; a drag goes '
      'on from there, up to the top limit and down to the lowest place', (
    t,
  ) async {
    PromoTab.sessionLift = null;
    await _pump(t, startMiddle: 189);
    expect(t.getRect(_tab).center.dy, closeTo(189, 0.01));
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, 60),
      const Duration(seconds: 1),
    );
    await t.pump();
    expect(t.getRect(_tab).center.dy, closeTo(249, 2));
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, 800),
      const Duration(seconds: 2),
    );
    await _settle(t);
    expect(_top(t), closeTo(_restTop, 0.01));
    await t.timedDragFrom(
      _grip(t),
      const Offset(0, -900),
      const Duration(seconds: 2),
    );
    await _settle(t);
    expect(_top(t), closeTo(_topLimit, 0.01));
  });

  testWidgets('a start under the lowest place stands at the lowest', (t) async {
    PromoTab.sessionLift = null;
    await _pump(t, startMiddle: 700);
    expect(_top(t), closeTo(_restTop, 0.01));
  });

  testWidgets('the place is kept for the app run', (t) async {
    PromoTab.sessionLift = 90;
    await _pump(t);
    expect(_top(t), closeTo(_restTop - 90, 0.01));
  });
}
