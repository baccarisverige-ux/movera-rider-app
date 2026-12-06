import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart';

Future<void> _pump(
  WidgetTester tester, {
  required List<String> taps,
  double floating = 1,
  bool reduceMotion = false,
  bool Function()? paymentCanOpen,
  bool parentSelects = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // Schedule is an action entry (opens its own page, never selected), as in
  // the app; Payment can be gated by [paymentCanOpen].
  // Fable step 5: like Home, the parent selects the tapped tab (a selecting
  // entry); the lens then moves once to it.
  var selected = 0;
  late StateSetter rebuild;
  const labels = ['Home', 'Payment', 'Schedule', 'Account'];
  LiquidGlassNavEntry entry(String icon, String label) => LiquidGlassNavEntry(
    iconAsset: icon,
    label: label,
    onTap: () {
      taps.add(label);
      if (parentSelects && label != 'Schedule') {
        rebuild(() => selected = labels.indexOf(label));
      }
    },
    selects: label != 'Schedule',
    canOpen: label == 'Payment' ? paymentCanOpen : null,
  );
  await tester.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, __) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 360,
              child: StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return LiquidGlassNavRow(
                    selectedIndex: selected,
                    floatingFraction: floating,
                    entries: [
                      entry(AppAssets.solarHome, 'Home'),
                      entry(AppAssets.solarWallet, 'Payment'),
                      entry(AppAssets.solarCalendar, 'Schedule'),
                      entry(AppAssets.solarUser, 'Account'),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

LiquidGlassNavRowState _state(WidgetTester tester) =>
    tester.state<LiquidGlassNavRowState>(find.byType(LiquidGlassNavRow));

final _lens = find.byKey(const ValueKey('liquid-glass-lens'));
final _capsule = find.byKey(const ValueKey('liquid-glass-capsule'));

double _lensOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(of: _lens, matching: find.byType(AnimatedOpacity)),
    )
    .opacity;

double _lensScale(WidgetTester tester) => tester
    .widget<AnimatedScale>(find.byKey(const ValueKey('liquid-glass-bar-scale')))
    .scale;

double _capsuleOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(of: _capsule, matching: find.byType(Opacity)),
    )
    .opacity;

void main() {
  testWidgets(
    'a tap lifts a glass lens that slides to the tab, then opens it',
    (tester) async {
      final taps = <String>[];
      await _pump(tester, taps: taps);
      expect(_state(tester).lift, 1);
      expect(_lensOpacity(tester), 1);

      await tester.tap(find.text('Schedule'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_state(tester).lift, greaterThan(0));
      expect(_state(tester).position, inExclusiveRange(0, 2));
      expect(
        taps,
        isEmpty,
        reason: 'the page opens once the lens has travelled',
      );

      await tester.pump(LiquidGlassNavRow.actionDelayMax);
      expect(taps, ['Schedule']);
      await tester.pumpAndSettle();
      expect(_state(tester).position, closeTo(2, 0.01));
      expect(_state(tester).lift, 1);
      expect(_lensOpacity(tester), 1);
    },
  );

  testWidgets('lens: 84x56 at rest, 97x74 fully round while touched', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    var lens = tester.getRect(_lens);
    expect(lens.width, closeTo(84, 0.5));
    expect(lens.height, closeTo(56, 0.5));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(_state(tester).touch, 1);
    // The bar is scaled 1.03 while pressed; measure in the row's own size.
    lens = tester.getRect(_lens);
    expect(lens.width / 1.03, closeTo(97, 0.5));
    expect(lens.height / 1.03, closeTo(74, 0.5));
    final glass = tester.widget(_lens) as dynamic;
    expect(glass.radius, closeTo(37, 0.01), reason: 'fully round');
    await gesture.up();
    await tester.pumpAndSettle();
    lens = tester.getRect(_lens);
    expect(lens.width, closeTo(84, 0.5));
  });

  testWidgets('a finger on the bar grows the bar by 3%, release shrinks it', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await tester.pump();
    expect(_state(tester).pressed, isTrue);
    expect(_lensScale(tester), 1.03);
    expect(LiquidGlassNavRow.pressScale, 1.03);
    await gesture.up();
    await tester.pump();
    expect(_lensScale(tester), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('tab under the lens: magnified copy, small tab hidden', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    double scale() => tester
        .widget<Transform>(find.byKey(const ValueKey('liquid-glass-magnified')))
        .transform
        .getMaxScaleOnAxis();
    double base(int i) => tester
        .widget<Opacity>(find.byKey(ValueKey('liquid-glass-base-$i')))
        .opacity;
    expect(scale(), closeTo(1.2, 0.02));
    expect(base(0), 0, reason: 'no double text under the lens');
    expect(base(1), 1);
    expect(base(3), 1);
    expect(
      find.descendant(of: _lens, matching: find.byType(RichText)),
      findsWidgets,
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(scale(), closeTo(1.22, 0.02));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('the lens follows the finger through a spring and stretches', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 16));
    // A fast swipe: the finger jumps two tabs in one frame.
    await gesture.moveBy(const Offset(180, 0));
    await tester.pump(const Duration(milliseconds: 16));
    final s = _state(tester);
    expect(s.position, greaterThan(0.2), reason: 'it moves at once');
    expect(s.position, lessThan(2.0), reason: 'not a 1:1 jump: it trails');
    expect(s.stretch, greaterThan(0.05), reason: 'stretches during the drag');
    expect(s.stretch, lessThanOrEqualTo(0.15));
    // Caught up within a few frames.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.position, closeTo(2.22, 0.05));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  for (final speed in [0.0, 1500.0, 2500.0]) {
    testWidgets('release at $speed px/s: settles within 300 ms, centred', (
      tester,
    ) async {
      await _pump(tester, taps: []);
      final s = _state(tester);
      final home = tester.getCenter(find.text('Home'));
      final gesture = await tester.startGesture(home);
      await gesture.moveBy(const Offset(20, 0));
      // Rest mid-slot (between Payment and Schedule), lens caught up.
      await gesture.moveTo(home + const Offset(135, 0));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(s.position, closeTo(1.5, 0.01));
      if (speed > 0) {
        // A flick: 4 frames at [speed] px/s, then release while moving.
        for (var i = 0; i < 4; i++) {
          await gesture.moveBy(Offset(speed * 0.016, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
      await gesture.up();
      // Where the finger was let go (the nearest tab), never Home here: the
      // parent selects it (Schedule waits as an action).
      await tester.pump(Duration.zero);
      final target = s.pending ?? s.widget.selectedIndex;
      expect(target, speed > 0 ? greaterThan(1) : isIn([1, 2]));
      var frames = 0;
      var peak = 0.0;
      while (frames < 40) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
        final over = (s.position - target).abs();
        if (frames > 1 && over > peak && s.position > target) peak = over;
        if (s.position == target && s.stretch == 0) break;
      }
      expect(frames * 16, lessThanOrEqualTo(300), reason: 'settle time');
      expect(s.position, target, reason: 'exactly centred at rest');
      expect(peak, lessThan(0.08), reason: 'overshoot under 8% of a tab');
      await tester.pumpAndSettle();
    });
  }

  for (final speed in [2500.0, 4000.0]) {
    for (final right in [true, false]) {
      testWidgets('long flick ${right ? 'right' : 'left'} at $speed px/s '
          'settles within 300 ms', (tester) async {
        await _pump(tester, taps: []);
        final s = _state(tester);
        final from = tester.getCenter(find.text(right ? 'Home' : 'Account'));
        if (!right) {
          // Slide to Account first so the lens starts there at rest.
          final g = await tester.startGesture(
            tester.getCenter(find.text('Home')),
          );
          await g.moveBy(const Offset(20, 0));
          await g.moveTo(from);
          await g.up();
          await tester.pumpAndSettle();
          expect(s.position, 3);
        }
        final gesture = await tester.startGesture(from);
        final step = (right ? 1 : -1) * speed * 0.016;
        for (var i = 0; i < 6; i++) {
          await gesture.moveBy(Offset(step, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pump(Duration.zero);
        final target = s.pending ?? s.widget.selectedIndex;
        var frames = 0;
        var peak = 0.0;
        while (frames < 40) {
          await tester.pump(const Duration(milliseconds: 16));
          frames++;
          final past = right ? s.position - target : target - s.position;
          if (past > peak) peak = past;
          if (s.position == target && s.stretch == 0) break;
        }
        expect(frames * 16, lessThanOrEqualTo(300), reason: 'settle time');
        expect(s.position, target);
        expect(peak, lessThan(0.08));
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets('pointer up after the bar is gone does not throw', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final dx in [-1.5, 1.5]) {
    testWidgets('tab hit boundary: ${dx < 0 ? 'left' : 'right'} of the '
        'Home|Payment edge by 1.5 px', (tester) async {
      final taps = <String>[];
      await _pump(tester, taps: taps);
      final payment = tester.getRect(find.byType(PremiumBottomNavItem).at(1));
      await tester.tapAt(Offset(payment.left + dx, payment.center.dy));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(taps, [dx < 0 ? 'Home' : 'Payment']);
    });
  }

  testWidgets('a resting finger idles the follow ticker', (tester) async {
    await _pump(tester, taps: []);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await gesture.moveBy(const Offset(60, 0));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a magnified tab does not take its neighbour\'s taps', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    final payment = tester.getRect(find.byType(PremiumBottomNavItem).at(1));
    // 2 px inside Payment's slot, next to the magnified Home tab.
    await tester.tapAt(Offset(payment.left + 2, payment.center.dy));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(taps, ['Payment']);
  });

  // Owner 2026-12-06: the lens is water: nearly clear fill and a light
  // shadow; the rim, the rainbow edge and the sizes stay as they were.
  testWidgets('glass fill is nearly clear water, rim and sizes unchanged', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    final boxes = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: _lens, matching: find.byType(DecoratedBox)),
        )
        .map((b) => b.decoration as BoxDecoration)
        .toList();
    final gradient =
        boxes.firstWhere((d) => d.gradient != null).gradient! as LinearGradient;
    for (final c in gradient.colors) {
      expect(c.a, lessThan(0.1), reason: 'nearly clear');
    }
    final lens = tester.getSize(_lens);
    expect(lens.width, closeTo(84, 0.5), reason: 'size unchanged');
    expect(lens.height, closeTo(56, 0.5), reason: 'size unchanged');
    expect(
      find.descendant(
        of: _lens,
        matching: find.byKey(const ValueKey('liquid-glass-shadow')),
      ),
      findsOneWidget,
      reason: 'light shadow outside the lens only',
    );
    expect(boxes.where((d) => d.boxShadow != null), isEmpty);
    final rim = boxes.firstWhere((d) => d.border != null).border! as Border;
    expect(rim.top.color, Colors.white.withValues(alpha: 0.9));
    expect(rim.top.width, 1);
    expect(kGlassRimColors, const [
      Color(0x00FFFFFF),
      Color(0x5500C2FF),
      Color(0x55FF4FD8),
      Color(0x55FFD24F),
      Color(0x00FFFFFF),
      Color(0x4400C2FF),
      Color(0x00FFFFFF),
    ]);
    // The coloured rim is painted ON TOP of the fill (inside it), so the
    // lighter fill never covers or fades it.
    final fill = find.descendant(
      of: _lens,
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            (w.decoration as BoxDecoration).gradient != null &&
            (w.decoration as BoxDecoration).border == null,
      ),
    );
    expect(
      find.descendant(
        of: fill.first,
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter != null,
        ),
      ),
      findsAtLeastNWidgets(2),
      reason: 'inner light edge and rainbow rim',
    );
  });

  for (final f in [1.0, 0.5, 0.0]) {
    testWidgets('the glass stays around the selected icon (floating $f)', (
      tester,
    ) async {
      await _pump(tester, taps: [], floating: f);
      expect(_lensOpacity(tester), 1);
      final lens = tester.getRect(_lens);
      final icon = tester.getRect(find.byType(PremiumBottomNavItem).first);
      expect(lens.center.dx, closeTo(icon.center.dx, 0.01));
      expect(lens.width, greaterThan(icon.width * 0.75));
    });
  }

  testWidgets('reduce motion: the lens follows the finger 1:1, no stretch', (
    tester,
  ) async {
    await _pump(tester, taps: [], reduceMotion: true);
    final s = _state(tester);
    final home = tester.getCenter(find.text('Home'));
    final gesture = await tester.startGesture(home);
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveTo(home + const Offset(135, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.position, closeTo(1.5, 0.01), reason: '1:1 with the finger');
    expect(s.stretch, 0);
    await gesture.moveTo(home + const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.position, closeTo(200 / 90, 0.01));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.position, 2, reason: 'snaps at once, no overshoot');
    expect(s.stretch, 0);
  });

  testWidgets(
    'sheet up (docked bar): a small light capsule rests, the glass plays',
    (tester) async {
      final taps = <String>[];
      await _pump(tester, taps: taps, floating: 0);
      expect(_capsuleOpacity(tester), 0);
      final capsule = tester.getRect(_capsule);
      final item = tester.getRect(find.byType(PremiumBottomNavItem).first);
      expect(capsule.width, lessThan(item.width - 5));
      expect(capsule.height, lessThan(item.height));

      await tester.tap(find.text('Payment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_state(tester).lift, greaterThan(0));
      await tester.pumpAndSettle();
      expect(taps, ['Payment']);
    },
  );

  // Owner 2026-12-04 (TestFlight 51): sliding the glass onto a tab and
  // releasing must open that tab, like a tap.
  for (final target in ['Payment', 'Schedule', 'Account']) {
    testWidgets('a slide from Home released on $target opens $target', (
      tester,
    ) async {
      final taps = <String>[];
      await _pump(tester, taps: taps);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Home')),
      );
      await gesture.moveBy(const Offset(20, 0));
      await gesture.moveTo(tester.getCenter(find.text(target)));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      await tester.pump();
      expect(taps, [target], reason: 'releasing the glass opens the tab');
      await tester.pumpAndSettle();
    });
  }

  testWidgets('a slide released back on Home opens nothing', (tester) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveTo(tester.getCenter(find.text('Payment')));
    await gesture.moveTo(tester.getCenter(find.text('Home')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(_state(tester).position, closeTo(0, 0.01));
  });

  // Fable step 1b (owner 2026-12-04): a slide whose finger leaves the bar
  // (more than LiquidGlassNavRow.cancelSlop) cancels like iOS.
  Future<TestGesture> slideToPayment(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveTo(tester.getCenter(find.text('Payment')));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    return gesture;
  }

  Rect bar(WidgetTester tester) =>
      tester.getRect(find.byType(LiquidGlassNavRow));

  for (final c in [
    (name: '300 pt above the bar', dy: -300.0, opens: false),
    (name: '20 pt above the bar', dy: -20.0, opens: true),
    (name: '60 pt below the bar', dy: 60.0, opens: false),
  ]) {
    testWidgets('a slide to Payment lifted ${c.name} '
        '${c.opens ? 'opens Payment' : 'opens nothing'}', (tester) async {
      final taps = <String>[];
      await _pump(tester, taps: taps);
      final gesture = await slideToPayment(tester);
      final r = bar(tester);
      final x = tester.getCenter(find.text('Payment')).dx;
      final y = c.dy < 0 ? r.top + c.dy : r.bottom + c.dy;
      await gesture.moveTo(Offset(x, y));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      if (c.opens) {
        expect(taps, ['Payment']);
      } else {
        expect(taps, isEmpty);
        expect(_state(tester).position, closeTo(0, 0.01));
      }
    });
  }

  testWidgets('finger outside the bar mid-slide: lens heads back to the '
      'selected tab, and follows again when the finger returns', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    final gesture = await slideToPayment(tester);
    await tester.pumpAndSettle();
    expect(_state(tester).position, closeTo(1, 0.05));
    final r = bar(tester);
    final x = tester.getCenter(find.text('Payment')).dx;
    await gesture.moveTo(Offset(x, r.top - 40 - 30 /* cancelSlop + 30 */));
    await tester.pumpAndSettle();
    expect(
      _state(tester).position,
      closeTo(0, 0.05),
      reason: 'outside the bar the lens returns to Home',
    );
    await gesture.moveTo(Offset(x, r.center.dy));
    await tester.pumpAndSettle();
    expect(
      _state(tester).position,
      closeTo(1, 0.05),
      reason: 'back inside, the lens follows the finger again',
    );
    await gesture.up();
    await tester.pump();
    await tester.pumpAndSettle();
  });

  // Fable step 2 (owner 2026-12-04): no fixed delay. A tab opens on the
  // touch-up frame; an action entry (Schedule) waits for the lens, at most
  // LiquidGlassNavRow.actionDelayMax.
  testWidgets('tap Payment: opens on the next frame, lens still travelling', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    await tester.tap(find.text('Payment'));
    await tester.pump();
    expect(taps, ['Payment']);
    // The page opened on the touch-up frame; the lens is still gliding.
    expect(_state(tester).widget.selectedIndex, 1);
    await tester.pump(const Duration(milliseconds: 16));
    expect(_state(tester).position, inExclusiveRange(0, 1));
    expect(taps, ['Payment']);
    await tester.pumpAndSettle();
    expect(taps, ['Payment']);
  });

  testWidgets('slide to Account, hold, lift: opens on the next frame', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveTo(tester.getCenter(find.text('Account')));
    await tester.pumpAndSettle();
    expect(_state(tester).position, closeTo(3, 0.01));
    await gesture.up();
    await tester.pump();
    expect(taps, ['Account']);
    await tester.pumpAndSettle();
    expect(taps, ['Account']);
  });

  testWidgets('action entry (selects: false) waits for the lens, at most '
      'actionDelayMax', (tester) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    await tester.tap(find.text('Schedule'));
    await tester.pump();
    expect(taps, isEmpty, reason: 'not on the touch-up frame');
    await tester.pump(LiquidGlassNavRow.actionDelayMax);
    expect(taps, ['Schedule']);
    await tester.pumpAndSettle();
    expect(taps, ['Schedule']);
  });

  testWidgets('action entry with the lens already resting on it opens at '
      'once', (tester) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Home')),
    );
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveTo(tester.getCenter(find.text('Schedule')));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pump();
    expect(taps, ['Schedule']);
    taps.clear();
    // Lens rests on Schedule (Home stays showing, nothing covers it).
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Schedule'));
    await tester.pump();
    expect(taps, ['Schedule']);
    await tester.pumpAndSettle();
  });

  testWidgets('canOpen false: nothing opens and the lens does not move', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps, paymentCanOpen: () => false);
    await tester.tap(find.text('Payment'));
    await tester.pump();
    for (var i = 0; i < 31; i++) {
      expect(_state(tester).position, 0);
      expect(_state(tester).pending, isNull);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(_state(tester).position, 0);
    expect(_state(tester).pending, isNull);
  });

  testWidgets('reduce motion: no lens, the tab opens at once', (tester) async {
    final taps = <String>[];
    await _pump(tester, taps: taps, reduceMotion: true);
    await tester.tap(find.text('Payment'));
    await tester.pump();
    expect(taps, ['Payment']);
    expect(_state(tester).lift, 0);
    expect(_state(tester).position, 1);
  });

  testWidgets('tapping the selected tab runs it without moving', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(taps, ['Home']);
    expect(_state(tester).position, 0);
  });

  testWidgets('a tab that opens nothing over Home glides back to Home', (
    tester,
  ) async {
    final taps = <String>[];
    await _pump(tester, taps: taps);
    await tester.tap(find.text('Schedule'));
    await tester.pump();
    await tester.pump(LiquidGlassNavRow.actionDelayMax);
    expect(taps, ['Schedule']);
    await tester.pump(LiquidGlassNavRow.actionFallback);
    await tester.pumpAndSettle();
    expect(_state(tester).position, closeTo(0, 0.01));
  });

  // Owner 2026-12-04 (TestFlight): with the soft-grey fill the selected
  // icon and label were washed out because the lens was painted over them.
  // Owner 2026-12-06 (water lens): the nearly clear lens paints OVER the
  // tabs and shows the selected tab magnified, dark #12201C, inside it.
  testWidgets('the selected icon and label show magnified in the glass', (
    tester,
  ) async {
    await _pump(tester, taps: []);
    final stack = tester.widget<Stack>(
      find.ancestor(of: _lens, matching: find.byType(Stack)).last,
    );
    bool holds(Widget child, Finder f) {
      final inside = find.descendant(of: find.byWidget(child), matching: f);
      return inside.evaluate().isNotEmpty;
    }

    int indexOf(Finder f) => stack.children.indexWhere((c) => holds(c, f));
    final lensAt = indexOf(_lens);
    final tabsAt = indexOf(find.text('Home'));
    expect(lensAt, isNonNegative);
    expect(lensAt, greaterThan(tabsAt), reason: 'lens paints over the tabs');
    // The magnified label keeps a readable contrast inside the clear lens.
    final colour = LiquidGlassNavRow.lensInk;
    expect(
      find.descendant(
        of: _lens,
        matching: find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text.toPlainText() == 'Home' &&
              w.text.style?.color == colour,
        ),
      ),
      findsOneWidget,
    );
    double channel(double v) {
      if (v <= 0.03928) return v / 12.92;
      return math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    double lum(Color c) {
      final r = channel(c.r);
      final g = channel(c.g);
      final b = channel(c.b);
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    }

    final fill = lum(const Color.fromARGB(255, 244, 245, 246));
    final text = lum(colour);
    final light = math.max(fill, text) + 0.05;
    final dark = math.min(fill, text) + 0.05;
    final ratio = light / dark;
    expect(ratio, greaterThanOrEqualTo(4.5));
  });
}
