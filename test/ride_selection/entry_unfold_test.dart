// Owner 2026-12-10 (mockup "UNFOLD"): the footer's one-time entry
// animation; off by default, instant with the OS "reduce motion".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart'
    show SelectRideEntryUnfold;

import 'v38/v38_kit.dart';

void main() {
  v38SetUp();
  const start = ValueKey('select-ride-book-start');
  const select = ValueKey('select-ride-book-text-economy');

  testWidgets('off by default: the footer shows at once', (t) async {
    await pumpV38(t, settle: false);
    await t.pump();
    expect(find.byKey(start), findsNothing);
    await v38Frames(t, 5);
    expect(find.byKey(select), findsOneWidget);
    await v38Close(t);
  });

  testWidgets('on: "Start your journey", then Select <ride> after the unfold, '
      'once', (t) async {
    SelectRideEntryUnfold.enabled = true;
    addTearDown(() => SelectRideEntryUnfold.enabled = false);
    await pumpV38(t, settle: false);
    await t.pump(const Duration(milliseconds: 1000));
    expect(find.byKey(start), findsOneWidget);
    expect(find.byKey(select), findsNothing);
    await v38Frames(t, 25);
    expect(find.byKey(start), findsNothing);
    expect(find.byKey(select), findsOneWidget);
    // No repeat: moving the sheet does not play it again.
    await v38JumpTo(t, 'full');
    await v38JumpTo(t, 'middle');
    await t.pump();
    expect(find.byKey(start), findsNothing);
    await v38Close(t);
  });

  testWidgets('on, with reduce motion: everything shows at once', (t) async {
    SelectRideEntryUnfold.enabled = true;
    addTearDown(() => SelectRideEntryUnfold.enabled = false);
    await pumpV38(t, settle: false, reduceMotion: true);
    await v38Frames(t, 3);
    expect(find.byKey(start), findsNothing);
    expect(find.byKey(select), findsOneWidget);
    await v38Close(t);
  });
}
