import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'c9_slow_server_harness.dart';

/// C9, L's NO (REPORT-L 8a9db70): rider 1 (50,00 kr, a saved Visa) opens
/// the Payments tab while every answer takes 1 s, and signs out at 0.3 s.
/// The answers still on their way must not be written into the memory
/// after the sign-out: rider 2 (70,00 kr), or rider 1 signing in again,
/// first sees nothing of them: no credit, no card, no default mark, no
/// refund. Every read notes the sign-in it began under (session A 21:43).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> riderOneSignsOutAt300ms(
    WidgetTester t, {
    required bool tabStaysOpen,
    required Future<void> Function() signOut,
  }) async {
    final memory = appPaymentScreenMemory();
    await openAndWatch(
      t,
      SlowServer(const Duration(seconds: 1)),
      memory: memory,
      length: const Duration(milliseconds: 300),
    );
    if (!tabStaysOpen) {
      await t.pumpWidget(const SizedBox());
    }
    await signOut();
    expect(memory.isEmpty, isTrue, reason: 'forgotten at the sign-out');
    // Rider 1's answers arrive after the sign-out.
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> nextOpeningShowsNothingOfRiderOne(WidgetTester t) async {
    final frames = await openAndWatch(
      t,
      SlowServer(
        const Duration(seconds: 1),
        balanceMinor: 7000,
        refunds: false,
      ),
      memory: appPaymentScreenMemory(),
      length: const Duration(milliseconds: 500),
    );
    final first = frames.first;
    final leaks = [
      if (first.balance != null) 'credit ${first.balance}',
      if (first.parts.contains('card:pm_visa')) 'card pm_visa',
      if (first.marked != null) 'default mark ${first.marked}',
      if (first.parts.contains('refund')) 'refund',
      for (final frame in frames)
        if (frame.balance?.contains('50,00') ?? false)
          '50,00 kr at ${frame.at.inMilliseconds} ms',
    ];
    expect(leaks, isEmpty, reason: 'first frame: $first');
    // Rider 2's own answers and the quiet timer end before the test does.
    await t.pump(const Duration(seconds: 3));
  }

  // A sign-out, and another rider's sign-in (enterSessionAs runs the same
  // wipe, see c9_payments_tab_memory_test), forget the memory through
  // resetInMemory; the next sign-in, of rider 2 or of rider 1 again,
  // opens on it.
  for (final open in const [true, false]) {
    final where = open ? 'tab still open' : 'tab closed';
    testWidgets('$where: the next rider sees nothing of rider 1', (t) async {
      await riderOneSignsOutAt300ms(
        t,
        tabStaysOpen: open,
        signOut: () async => UserDataWipe.resetInMemory(),
      );
      await nextOpeningShowsNothingOfRiderOne(t);
    });
  }
}
