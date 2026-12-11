// Owner 2026-12-10 (UNFOLD final, "Simple & classy"): the footer's entry
// animation (once, under 1 s), the Select name roll, the press scale; no
// movement with the OS "reduce motion".
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart'
    show SelectRideEntryUnfold;

import 'v38/v38_kit.dart';

void main() {
  v38SetUp();
  final book = find.byKey(const ValueKey('select-ride-book'));
  final economy = find.byKey(const ValueKey('select-ride-book-text-economy'));

  double radiusOf(WidgetTester t) {
    final m = t.widget<Material>(
      find.ancestor(of: book, matching: find.byType(Material)).first,
    );
    return (m.borderRadius! as BorderRadius).topLeft.x;
  }

  testWidgets('on by default', (t) async {
    expect(SelectRideEntryUnfold.enabled, isTrue);
  });

  // Owner 2026-12-10 (final): no opening animation: the Select button,
  // the pay row and the schedule square are there at once and still.
  testWidgets('opening: Select <ride>, the pay row and the schedule square '
      'are there at once and still; radius 12; tappable', (t) async {
    await pumpV38(t, settle: false);
    await t.pump();
    expect(economy, findsOneWidget);
    expect(find.text('Start your journey'), findsNothing);
    expect(t.widget<InkWell>(book).onTap, isNotNull);
    final pay = find.byKey(const ValueKey('select-ride-payment')).first;
    final later = find.byKey(const ValueKey('select-ride-book-later-square'));
    final first = (t.getRect(book), t.getRect(pay), t.getRect(later));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
      expect((t.getRect(book), t.getRect(pay), t.getRect(later)), first);
    }
    expect(radiusOf(t), 12);
    // No fade either: nothing in the footer is see-through.
    for (final o in t.widgetList<Opacity>(
      find.ancestor(of: book, matching: find.byType(Opacity)),
    )) {
      expect(o.opacity, 1);
    }
    await v38Close(t);
  });

  testWidgets('reduce motion: no movement', (t) async {
    await pumpV38(t, settle: false, reduceMotion: true);
    await t.pump();
    final first = t.getRect(book);
    await v38Frames(t, 10);
    expect(t.getRect(book), first);
    expect(radiusOf(t), 12);
    await v38Close(t);
  });

  testWidgets('a new chosen ride rolls its name in (0.25 s)', (t) async {
    await pumpV38(t);
    await t.tap(v38Tile('comfort').first);
    await t.pump(const Duration(milliseconds: 100));
    // Mid-roll: the old name going up, the new one coming in.
    expect(economy, findsOneWidget);
    final comfort = find.byKey(const ValueKey('select-ride-book-text-comfort'));
    expect(comfort, findsOneWidget);
    expect(t.getCenter(economy).dy, lessThan(t.getCenter(comfort).dy));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    expect(economy, findsNothing);
    expect(comfort, findsOneWidget);
    await v38Close(t);
  });

  // Owner 2026-12-10 (final): no animation on the buttons at all; a press
  // only gives the light haptic (the 0.97 scale is off).
  testWidgets('a press: no scale, the button keeps its size; the light '
      'haptic', (t) async {
    await pumpV38(t);
    final haptics = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add('${call.arguments}');
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final before = t.getRect(book);
    final g = await t.startGesture(t.getCenter(book));
    // The tap-down comes after the press timeout (about 100 ms).
    await t.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const ValueKey('select-ride-book-press')), findsNothing);
    expect(t.getRect(book), before);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    await g.cancel();
    await t.pump();
    await v38Close(t);
  });

  testWidgets('off: the footer as before (radius 7, no movement)', (t) async {
    SelectRideEntryUnfold.enabled = false;
    addTearDown(() => SelectRideEntryUnfold.enabled = true);
    await pumpV38(t, settle: false);
    await t.pump();
    final first = t.getRect(book);
    await v38Frames(t, 10);
    expect(t.getRect(book), first);
    expect(radiusOf(t), 7);
    expect(find.byKey(const ValueKey('select-ride-book-press')), findsNothing);
    await v38Close(t);
  });
}
