// Owner 2026-12-10 (UNFOLD final, "Simple & classy"): the footer's entry
// animation (once, under 1 s), the Select name roll, the press scale; no
// movement with the OS "reduce motion".
import 'package:flutter/material.dart';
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

  testWidgets('entry: Select <ride> from the first frame, tappable; done in '
      'under 1 s with radius 12; plays once', (t) async {
    await pumpV38(t, settle: false);
    await t.pump();
    expect(economy, findsOneWidget);
    expect(find.text('Start your journey'), findsNothing);
    expect(t.widget<InkWell>(book).onTap, isNotNull);
    final early = t.getRect(book);
    await t.pump(const Duration(milliseconds: 900));
    await t.pump();
    final done = t.getRect(book);
    expect(early.top, greaterThan(done.top), reason: 'it rose');
    expect(radiusOf(t), 12);
    await v38Frames(t, 20);
    expect(t.getRect(book), done, reason: 'it stays');
    // Plays once: moving the sheet does not move the button again.
    await v38JumpTo(t, 'full');
    await v38JumpTo(t, 'middle');
    await t.pump(const Duration(milliseconds: 16));
    expect(t.getRect(book), done);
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

  testWidgets('a press scales the button to 0.97, then back', (t) async {
    await pumpV38(t);
    final press = find.byKey(const ValueKey('select-ride-book-press'));
    final g = await t.startGesture(t.getCenter(book));
    await t.pump();
    expect(t.widget<AnimatedScale>(press).scale, 0.97);
    await g.cancel();
    await t.pump();
    expect(t.widget<AnimatedScale>(press).scale, 1);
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
